#===============================================================================
# Ocarina - the screen (320x288).
#   top:     the ocarina (click a hole / press its key) and the note panel
#   middle:  the song as tabs (a little ocarina, the note and its hold time
#            for each note; the "+" box at the end is a new note)
#   bottom:  the buttons (click them, or use the keys in brackets in Help)
# Two modes (Tab switches):
#   BUILD  holes toggle; Save puts the note in the song and goes to the next
#   LIVE   hold the hole keys, hold Blow (Space) to play; Enter records:
#          every note played goes into the song with how long it was held
# Editing a note that's already in the song changes it straight away.
#===============================================================================
module Ocarina
  class Screen
    BG         = Color.new(26, 32, 54)
    PANEL      = Color.new(46, 56, 92)
    PANEL_HI   = Color.new(70, 84, 132)
    TEXT       = Color.new(248, 248, 248)
    DIM        = Color.new(165, 175, 205)
    DARK       = Color.new(20, 20, 28)
    ACCENT     = Color.new(250, 210, 90)
    REC        = Color.new(235, 70, 70)
    SEL        = Color.new(120, 200, 255)
    CLAY       = Color.new(196, 124, 80)
    CLAY_DARK  = Color.new(128, 72, 44)
    CLAY_LIGHT = Color.new(226, 164, 116)
    COVER      = Color.new(34, 24, 20)
    OPEN       = Color.new(252, 240, 220)

    BODY      = [108, 80, 96, 44]        # ellipse cx, cy, rx, ry
    PANEL_X   = 208
    STRIP_Y   = 154
    BOX_W     = 38
    BOX_H     = 50
    BOXES     = 8
    BTN_Y     = 210
    BTN_W     = 61
    BTN_H     = 24
    HOLD_STEPS = [10, 25, 50, 100, 250]
    NEW_HOLDS  = [100, 250, 500, 750, 1000, 1500, 2000]
    SLIPS      = [0, 30, 60, 100, 150, 200]
    REST_MINS  = [100, 150, 250, 400, 600]
    GAPS       = [0, 10, 25, 50, 80]
    VOLUMES    = [20, 40, 60, 80, 100]

    # mode: :build / :live; song: a saved song's name to open; autoplay: play
    # it and close when it ends (pbOcarinaPlaySong); listen: a shared song
    # ({ name:, owner:, notes: } from 005_Online.rb) to listen to (LISTEN mode)
    def initialize(mode = :build, song = nil, autoplay = false, listen = nil)
      @mode = mode == :live ? :live : :build
      @set = Ocarina.settings
      @name = ""
      @notes = []
      if song && Ocarina.songs[song]
        @name = song
        @notes = Ocarina.songs[song].map(&:dup)
      end
      @listen = listen
      if listen
        @mode = :listen
        @name = listen[:name].to_s
        @notes = listen[:notes].map(&:dup)
      end
      @saved_as = @name.empty? ? nil : @name
      @dirty = false
      @sel = listen ? 0 : @notes.length
      @cur = Note.new(Ocarina.fingering(NOTE_NAMES.index("C5")), @set[:new_hold], false)
      @undo = []
      @first = 0
      @playback = nil
      @autoplay = autoplay
      @rec = false
      @live = nil            # [mask, note index, started at] while a note sounds
      @last_blow_end = nil
      @slip = 0.0
      @hover = nil
      @redraw = true
      @quit = false
    end

    def main
      start
      start_playback(0) if @autoplay || @listen
      enter_live if @mode == :live && !@autoplay
      until @quit
        Graphics.update
        Input.update
        update
        draw if @redraw
      end
    ensure
      Sound.stop(false)
      dispose
    end

    def start
      @viewport = Viewport.new(0, 0, Graphics.width, Graphics.height)
      @viewport.z = 99_990          # under the message windows (99_999)
      @sprite = Sprite.new(@viewport)
      @sprite.bitmap = Bitmap.new(Graphics.width, Graphics.height)
      pbSetSystemFont(@sprite.bitmap)
      @keys_ok = check_keys
      draw
    end

    def dispose
      @sprite&.bitmap&.dispose
      @sprite&.dispose
      @viewport&.dispose
    end

    #===========================================================================
    # input
    #===========================================================================
    def down?(k) = k && @keys_ok.include?(k) && Input.pressex?(k)
    def hit?(k) = k && @keys_ok.include?(k) && Input.triggerex?(k)
    def rep?(k) = Input.repeatex?(k)
    def shift? = Input.pressex?(:LSHIFT) || Input.pressex?(:RSHIFT)
    def ctrl? = Input.pressex?(:LCTRL) || Input.pressex?(:RCTRL)

    # the keys this mkxp knows (an unknown name raises): checked once
    def check_keys
      ok = []
      (BINDABLE + %i[Z TAB RETURN KP_ENTER ESCAPE BACKSPACE DELETE INSERT HOME END UP DOWN LEFT RIGHT F5]).uniq.each do |k|
        begin
          Input.pressex?(k)
          ok << k
        rescue StandardError
          nil
        end
      end
      ok
    end

    def update
      now = System.uptime
      update_mouse
      if @autoplay
        if @playback
          update_playback(now)
          stop_playback if hit?(:ESCAPE) || Input.trigger?(Input::MOUSELEFT)
        end
        @quit = true unless @playback
        return
      end
      update_playback(now) if @playback
      return update_listen if @listen
      @mode == :live ? update_live(now) : update_build
      return if @quit
      update_common
      @redraw = true if Graphics.frame_count % 20 == 0 && (@rec || @playback)
      @redraw = true if @live && Graphics.frame_count % 6 == 0
    end

    # LISTEN: Space / Enter / F5 plays (from the selected note) or stops, Esc goes back,
    # Left/Right look through the notes
    def update_listen
      if hit?(:SPACE) || hit?(:RETURN) || hit?(:KP_ENTER) || hit?(:F5)
        @playback ? stop_playback : start_playback(@sel >= @notes.length ? 0 : @sel)
      elsif hit?(:ESCAPE)
        @playback ? stop_playback : (@quit = true)
      elsif !@playback && rep?(:LEFT)
        select(@sel - 1)
      elsif !@playback && rep?(:RIGHT)
        select(@sel + 1)
      end
      @redraw = true if @playback && Graphics.frame_count % 20 == 0
    end

    def update_common
      if hit?(:TAB)
        set_mode(@mode == :live ? :build : :live)
      elsif hit?(:F5)
        @playback ? stop_playback : start_playback(shift? ? [@sel, @notes.length - 1].min : 0)
      elsif hit?(:ESCAPE)
        @playback ? stop_playback : menu
      elsif rep?(:LEFT)
        select(@sel - 1)
      elsif rep?(:RIGHT)
        select(@sel + 1)
      elsif hit?(:HOME)
        select(0)
      elsif hit?(:END)
        select(@notes.length)
      elsif rep?(:UP)
        change_hold(+1)
      elsif rep?(:DOWN)
        change_hold(-1)
      elsif ctrl? && hit?(:Z)
        undo
      elsif hit?(:DELETE) || hit?(:BACKSPACE)
        delete_note
      end
    end

    def update_build
      HOLES.each_index do |h|
        toggle_hole(h) if hit?(@set[:keys][h])
      end
      if hit?(:RETURN) || hit?(:KP_ENTER)
        save_note
      elsif hit?(:INSERT)
        insert_note
      elsif (hit?(@set[:blow_key]) && !@set[:keys].include?(@set[:blow_key])) ||
            (hit?(:SPACE) && !@set[:keys].include?(:SPACE))
        preview
      elsif hit?(:Z) && !ctrl? && !@set[:keys].include?(:Z)
        toggle_rest
      end
    end

    #---------------------------------------------------------------------------
    # the mouse
    def update_mouse
      pos = (Mouse.getMousePos rescue nil)
      hov = pos ? thing_at(*pos) : nil
      if hov != @hover
        @hover = hov
        @redraw = true
      end
      return unless pos && Input.trigger?(Input::MOUSELEFT)
      return if @autoplay
      case hov&.first
      when :hole   then toggle_hole(hov[1]) if @mode == :build && !@playback
      when :box    then select(@first + hov[1])
      when :button then action(hov[1])
      end
    end

    def thing_at(x, y)
      HOLES.each_with_index do |h, i|
        r = h[5] + (h[5] < 6 ? 4 : 2)
        return [:hole, i] if (x - h[3])**2 + (y - h[4])**2 <= r * r
      end
      if y >= STRIP_Y && y < STRIP_Y + BOX_H
        j = (x - 3) / (BOX_W + 1)
        return [:box, j] if j >= 0 && j < BOXES && @first + j <= @notes.length
      end
      if y >= BTN_Y
        r = (y - BTN_Y) / (BTN_H + 2)
        c = (x - 2) / (BTN_W + 2)
        b = buttons.dig(r, c) if r >= 0 && c >= 0
        return [:button, b[1]] if b
      end
      nil
    end

    #===========================================================================
    # the song
    #===========================================================================
    def editing? = @sel < @notes.length
    def shown_note = editing? ? @notes[@sel] : @cur

    def push_undo
      @undo << [@notes.map(&:dup), @sel]
      @undo.shift while @undo.length > 60
    end

    def undo
      return if @undo.empty?
      @notes, @sel = @undo.pop
      @cur = @notes[@sel].dup if editing?
      changed
    end

    def changed
      @dirty = true
      @redraw = true
    end

    def select(i)
      @sel = i.clamp(0, [@notes.length - (@listen ? 1 : 0), 0].max)
      @cur = @notes[@sel].dup if editing?
      @redraw = true
    end

    # a change to the note on screen: straight into the song if it's already there
    def edit
      push_undo if editing?
      yield @cur
      if editing?
        @notes[@sel] = @cur.dup
        changed
      end
      @redraw = true
    end

    def toggle_hole(h)
      edit do |n|
        n.mask ^= (1 << h)
        n.rest = false
      end
    end

    def toggle_rest = edit { |n| n.rest = !n.rest }

    def change_hold(dir)
      step = @set[:hold_step] * (shift? ? 5 : 1)
      edit { |n| n.ms = (n.ms + dir * step).clamp(MIN_HOLD, MAX_HOLD) }
    end

    def set_note(i)
      edit do |n|
        n.mask = Ocarina.fingering(i)
        n.rest = false
      end
      preview
    end

    # Save: the new note goes in the song; on to the next one
    def save_note
      if editing?
        select(@sel + 1)
      else
        push_undo
        @notes << @cur.dup
        @sel = @notes.length
        changed
      end
    end

    def insert_note
      push_undo
      @notes.insert(@sel, @cur.dup)
      @sel += 1
      @cur = @notes[@sel].dup if editing?
      changed
    end

    def delete_note
      return unless editing?
      push_undo
      @notes.delete_at(@sel)
      @cur = @notes[@sel].dup if editing?
      changed
    end

    def set_mode(m)
      stop_recording
      stop_live
      @mode = m
      enter_live if m == :live
      @redraw = true
    end

    # LIVE: taps start from the note on screen; recording starts by itself
    def enter_live
      @tap_mask = shown_note.rest ? Ocarina.fingering(NOTE_NAMES.index("C5")) : shown_note.mask
      start_recording if @set[:live_rec]
    end

    #===========================================================================
    # playing: the Play button (one note), the song, live
    #===========================================================================
    def preview
      n = shown_note
      @playback = { notes: [n.dup], i: -1, next_at: System.uptime, stop_at: nil, preview: true }
      advance(System.uptime)
    end

    def start_playback(from)
      return if @notes.empty?
      stop_recording
      stop_live
      @playback = { notes: @notes, i: from - 1, next_at: System.uptime, stop_at: nil }
      advance(System.uptime)
    end

    def stop_playback
      Sound.stop
      @playback = nil
      @redraw = true
    end

    def update_playback(now)
      pb = @playback
      if pb[:stop_at] && now >= pb[:stop_at]
        Sound.stop
        pb[:stop_at] = nil
      end
      advance(now) if now >= pb[:next_at]
    end

    def advance(now)
      pb = @playback
      pb[:i] += 1
      notes = pb[:notes]
      if pb[:i] >= notes.length
        stop_playback
        return
      end
      n = notes[pb[:i]]
      len = n.ms / 1000.0
      start = [pb[:next_at], now - 0.05].max     # keeps time, unless a frame was very late
      pb[:next_at] = start + len
      pb[:stop_at] = nil
      if n.rest
        Sound.stop
      else
        i = Ocarina.note_for(n.mask)[0]
        gap = [@set[:note_gap] / 1000.0, len / 3].min
        nxt = notes[pb[:i] + 1]
        nxt_i = nxt && !nxt.rest ? Ocarina.note_for(nxt.mask)[0] : nil
        Sound.play(i, gap <= 0 && Sound.playing? && Sound.note != i)
        if gap > 0
          pb[:stop_at] = pb[:next_at] - gap
        elsif nxt_i.nil? || nxt_i == i
          pb[:stop_at] = pb[:next_at] - 0.02    # the same note again: a tiny break
        end
      end
      unless pb[:preview]
        @first = pb[:i] if pb[:i] < @first || pb[:i] >= @first + BOXES
      end
      @redraw = true
    end

    def playing_index = @playback && !@playback[:preview] ? @playback[:i] : nil

    #---------------------------------------------------------------------------
    # live
    def live_mask
      return (@tap_mask ||= Ocarina.fingering(NOTE_NAMES.index("C5"))) if @set[:key_style] == :tap
      m = 0
      @set[:keys].each_with_index { |k, h| m |= (1 << h) if down?(k) }
      m ^= ALL if @set[:key_style] == :lift
      m ^= (1 << LT) | (1 << RT) if @set[:thumbs_invert]
      m
    end

    # (tapping: auto blow would stop between taps, so it's the blow key)
    def blowing?
      return @set[:keys].any? { |k| down?(k) } if @set[:auto_blow] && @set[:key_style] != :tap
      down?(@set[:blow_key])
    end

    def update_live(now)
      if hit?(:RETURN) || hit?(:KP_ENTER)
        @rec ? stop_recording : start_recording
      end
      return if @playback
      if @set[:key_style] == :tap
        live_mask
        @set[:keys].each_with_index { |k, h| @tap_mask ^= (1 << h) if hit?(k) }
      end
      mask = live_mask
      if mask != @live_shown
        @live_shown = mask
        @redraw = true
      end
      if blowing?
        i = Ocarina.note_for(mask)[0]
        if @live.nil?
          @joined = false        # a new breath
          @after_slip = false
          rest_before(now)
          Sound.play(i)
          @live = [mask, i, now]
        elsif @live[0] != mask
          end_segment(now)
          Sound.play(i, true) if Sound.note != i
          @live = [mask, i, now]
        end
      elsif @live
        end_segment(now)
        Sound.stop
        @live = nil
        @last_blow_end = now
      end
    end

    def stop_live
      end_segment(System.uptime) if @live
      Sound.stop
      @live = nil
    end

    def start_recording
      push_undo
      @rec = true
      @rec_any = false
      @joined = false
      @last_blow_end = nil
      @sel = @notes.length
      @redraw = true
    end

    def stop_recording
      return unless @rec
      end_segment(System.uptime) if @live
      @live[2] = System.uptime if @live
      @rec = false
      Ocarina.store_song(LIVE_TAKE, @notes) if @rec_any   # a backup of the take
      @redraw = true
    end

    # a silence long enough between two notes: a rest
    def rest_before(now)
      return unless @rec && @rec_any && @last_blow_end && @set[:record_rests]
      ms = ((now - @last_blow_end) * 1000).round
      return if ms < @set[:rest_min]
      @notes << Note.new(ALL, ms.clamp(MIN_HOLD, MAX_HOLD), true)
      @sel = @notes.length
      changed
    end

    # the note that was sounding ends: into the song (a too-short one is a slip)
    def end_segment(now)
      return unless @rec && @live
      ms = ((now - @live[2]) * 1000).round
      last = @notes.last
      if ms < @set[:min_note]
        # a slip: its time goes to the note it came straight after (same breath)
        if last && !last.rest && @rec_any && @joined
          last.ms = (last.ms + ms).clamp(MIN_HOLD, MAX_HOLD)
          @after_slip = true
        end
        return
      end
      if last && @rec_any && @joined && @after_slip && !last.rest && last.mask == @live[0]
        last.ms = (last.ms + ms).clamp(MIN_HOLD, MAX_HOLD)    # the same note either side of a slip
      else
        @notes << Note.new(@live[0], ms.clamp(MIN_HOLD, MAX_HOLD), false)
      end
      @after_slip = false
      @joined = true
      @rec_any = true
      @sel = @notes.length
      @first = [@notes.length - BOXES + 1, 0].max
      changed
    end

    #===========================================================================
    # buttons and menus
    #===========================================================================
    def buttons
      song = @playback && !@playback[:preview] ? [_INTL("Stop"), :stop] : [_INTL("Song"), :play_song]
      if @listen
        return [[@playback ? [_INTL("Stop"), :stop] : [_INTL("Play"), :listen_play], [_INTL("<"), :left], [_INTL(">"), :right],
                 [_INTL("Copy"), :copy], [_INTL("Back"), :back]]]
      end
      top = if @mode == :build
              [[_INTL("Play"), :preview], [_INTL("Save"), :save], [_INTL("Insert"), :insert],
               [_INTL("Delete"), :delete], [_INTL("Rest"), :rest]]
            else
              [[@rec ? _INTL("Stop") : _INTL("Rec"), :record], [_INTL("Delete"), :delete], [_INTL("Undo"), :undo],
               [_INTL("<"), :left], [_INTL(">"), :right]]
            end
      [top,
       [[_INTL("Hold-"), :hold_down], [_INTL("Hold+"), :hold_up], [_INTL("Notes"), :pick_note], song, [_INTL("Undo"), :undo]],
       [[@mode == :build ? _INTL("Live") : _INTL("Build"), :mode], [_INTL("Songs"), :songs], [_INTL("Setup"), :settings],
        [_INTL("Help"), :help], [_INTL("Quit"), :quit]]]
    end

    def action(a)
      stop_playback if @playback && a != :hold_down && a != :hold_up
      case a
      when :preview   then preview
      when :save      then save_note
      when :insert    then insert_note
      when :delete    then delete_note
      when :rest      then toggle_rest
      when :hold_down then change_hold(-1)
      when :hold_up   then change_hold(+1)
      when :pick_note then pick_note
      when :play_song then start_playback(0)
      when :stop      then nil
      when :undo      then undo
      when :left      then select(@sel - 1)
      when :right     then select(@sel + 1)
      when :record    then @rec ? stop_recording : start_recording
      when :mode      then set_mode(@mode == :live ? :build : :live)
      when :songs     then songs_menu
      when :settings  then settings_menu
      when :help      then help
      when :quit      then quit
      when :listen_play then start_playback(@sel >= @notes.length ? 0 : @sel)
      when :copy      then copy_shared
      when :back      then @quit = true
      end
    end

    # LISTEN: a copy of the shared song in my own songs (to learn it / edit it)
    def copy_shared
      base = Ocarina.clean_name("#{@name} (#{@listen[:owner]})")
      name = base
      n = 2
      while Ocarina.songs.key?(name)
        name = Ocarina.clean_name(base[0, 20]) + " #{n}"
        n += 1
      end
      Ocarina.store_song(name, @notes)
      ask(_INTL("Saved a copy as {1}. It's in Songs > Load a song.", name), [_INTL("OK")])
    end

    def ask(text, cmds, cancel = -1, default = 0)
      Sound.stop
      @redraw = true
      draw
      pbMessage(text, cmds, cancel, nil, default)
    end

    def menu
      stop_live
      cmds = [_INTL("Play song"), _INTL("Play from the selected note"), _INTL("Pick a note"),
              _INTL("Songs..."), _INTL("Settings"), _INTL("Help"), _INTL("Quit")]
      case ask(_INTL("Ocarina"), cmds)
      when 0 then start_playback(0)
      when 1 then start_playback([@sel, @notes.length - 1].min)
      when 2 then pick_note
      when 3 then songs_menu
      when 4 then settings_menu
      when 5 then help
      when 6 then quit
      end
    end

    def pick_note
      cmds = NOTE_NAMES.each_with_index.map { |n, i| format("%s  (%d Hz)", n, Ocarina.freq(i).round) }
      cur = Ocarina.note_for(shown_note.mask)[0]
      i = ask(_INTL("Which note?"), cmds, -1, cur)
      set_note(i) if i && i >= 0
    end

    def songs_menu
      cmds = [_INTL("Save song"), _INTL("Save as..."), _INTL("Rename"), _INTL("Load a song"),
              _INTL("New song"), _INTL("Delete a saved song"),
              _INTL("Share to the server"), _INTL("Listen to shared songs"), _INTL("Unshare a song"), _INTL("Back")]
      case ask(_INTL("Songs"), cmds)
      when 0 then save_song(false)
      when 1 then save_song(true)
      when 2 then rename
      when 3 then load_song
      when 4 then new_song
      when 5 then delete_saved
      when 6 then share
      when 7 then listen_shared
      when 8 then unshare
      end
    end

    #---------------------------------------------------------------------------
    # shared songs (005_Online.rb)
    def busy(text)
      @prompt = text
      @redraw = true
      draw
      yield
    ensure
      @prompt = nil
      @redraw = true
    end

    def online!
      return true if Online.online?
      ask(_INTL("You need to be online for shared songs."), [_INTL("OK")])
      false
    end

    def share
      return unless online!
      if @notes.none? { |n| !n.rest }
        ask(_INTL("The song has no notes yet."), [_INTL("OK")])
        return
      end
      @name = enter_name(@name) if @name.empty?
      return if @name.empty?
      return unless ask(_INTL("Share {1} ({2} notes) so everyone can listen to it?", @name, @notes.length),
                        [_INTL("Share"), _INTL("Cancel")], 2) == 0
      _ok, msg = busy(_INTL("Sharing...")) { Online.share(@name, @notes) }
      ask(msg, [_INTL("OK")])
      @redraw = true
    end

    def listen_shared
      return unless online!
      stop_live
      Ocarina.browse_shared(self)
      @redraw = true
    end

    def unshare
      return unless online!
      songs = busy(_INTL("Asking the server...")) { Online.list }
      return ask(_INTL("The server didn't answer."), [_INTL("OK")]) unless songs
      mine = songs.select { |s| s[:owner].casecmp?(Online.me) }
      return ask(_INTL("You haven't shared any songs."), [_INTL("OK")]) if mine.empty?
      i = ask(_INTL("Unshare which song?"), mine.map { |s| format("%s (%d listens)", s[:name], s[:plays]) })
      return unless i && i >= 0
      return unless ask(_INTL("Unshare {1}? Nobody will be able to listen to it.", mine[i][:name]),
                        [_INTL("Yes"), _INTL("No")], 2) == 0
      _ok, msg = busy(_INTL("Asking the server...")) { Online.unshare(mine[i][:id]) }
      ask(msg, [_INTL("OK")])
    end

    def enter_name(default)
      @redraw = true
      draw
      Ocarina.clean_name(pbMessageFreeText(_INTL("Song name?"), default, false, 24))
    end

    def save_song(as_new)
      name = @name
      name = enter_name(@name) if as_new || name.empty?
      return false if name.empty?
      if Ocarina.songs.key?(name) && name != @saved_as &&
         ask(_INTL("There's already a song called {1}. Replace it?", name), [_INTL("Yes"), _INTL("No")], 2) != 0
        return false
      end
      if @notes.empty?
        ask(_INTL("The song has no notes yet."), [_INTL("OK")])
        return false
      end
      @name = name
      unless Ocarina.store_song(@name, @notes)
        ask(_INTL("The song couldn't be saved."), [_INTL("OK")])
        return false
      end
      @saved_as = @name
      @dirty = false
      @redraw = true
      ask(_INTL("Saved {1}.", @name), [_INTL("OK")])
      true
    end

    def rename
      name = enter_name(@name)
      return if name.empty? || name == @name
      if @saved_as && Ocarina.songs.key?(@saved_as) && !Ocarina.songs.key?(name)
        Ocarina.songs[name] = Ocarina.songs.delete(@saved_as)
        Ocarina.save_songs
        @saved_as = name
      end
      @name = name
      @redraw = true
    end

    def keep_changes?
      return true unless @dirty && !@notes.empty?
      case ask(_INTL("Save the changes to {1}?", @name.empty? ? _INTL("this song") : @name),
               [_INTL("Save"), _INTL("Don't save"), _INTL("Cancel")], 3)
      when 0 then save_song(false)
      when 1 then true
      else false
      end
    end

    def load_song
      names = Ocarina.songs.keys
      if names.empty?
        ask(_INTL("There are no saved songs yet."), [_INTL("OK")])
        return
      end
      i = ask(_INTL("Load which song?"), names.map { |n| "#{n} (#{Ocarina.songs[n].length})" })
      return unless i && i >= 0 && keep_changes?
      @name = names[i]
      @saved_as = @name
      @notes = Ocarina.songs[@name].map(&:dup)
      @undo.clear
      @dirty = false
      @first = 0
      select(0)
    end

    def new_song
      return unless keep_changes?
      @name = ""
      @saved_as = nil
      @notes = []
      @undo.clear
      @dirty = false
      @first = 0
      select(0)
    end

    def delete_saved
      names = Ocarina.songs.keys
      return ask(_INTL("There are no saved songs."), [_INTL("OK")]) if names.empty?
      i = ask(_INTL("Delete which saved song?"), names)
      return unless i && i >= 0
      return unless ask(_INTL("Delete {1} for good?", names[i]), [_INTL("Yes"), _INTL("No")], 2) == 0
      Ocarina.delete_song(names[i])
      @saved_as = nil if @saved_as == names[i]
      @dirty = true if @name == names[i]
      @redraw = true
    end

    def quit
      stop_recording
      stop_live
      @quit = true if keep_changes?
    end

    def help
      [_INTL("BUILD: click a hole or press its key to cover/uncover it. Play hears the note, Save puts it in the song and goes to the next."),
       _INTL("Up/Down: hold time (Shift: x5). Left/Right or click a tab: pick a note to edit; changes go straight in. Insert puts the note before it, Delete removes it, Ctrl+Z undoes."),
       _INTL("Z or Rest: a silent note. Notes: pick a note by name and its fingering is set. F5: play the song (Shift+F5: from the selected note)."),
       _INTL("LIVE (Tab): hold the hole keys and hold {1} to blow. Change fingers while blowing to slur. Everything you play is recorded with how long you held it (Enter pauses). Each take is also kept as '{2}'.",
             @set[:auto_blow] ? _INTL("any hole key") : Ocarina.key_label(@set[:blow_key]), LIVE_TAKE),
       _INTL("Can't hold enough keys at once? Most keyboards stop at 6 or so. Setup > Hole keys: 'hold = lift' (holes rest covered) or 'tap = flip' (tap a key to flip its hole)."),
       _INTL("Wrong notes: Tab back to BUILD to fix or delete them. Slips shorter than {1} ms are left out (Setup).", @set[:min_note]),
       _INTL("Keys: L hand {1}, R hand {2}, thumbs L {3} R {4}, sub-holes L {5} R {6}. Setup changes them.",
             @set[:keys][0, 4].map { |k| Ocarina.key_label(k) }.join,
             @set[:keys][4, 4].map { |k| Ocarina.key_label(k) }.join,
             Ocarina.key_label(@set[:keys][LT]), Ocarina.key_label(@set[:keys][RT]),
             Ocarina.key_label(@set[:keys][SL]), Ocarina.key_label(@set[:keys][SR]))].each do |t|
        ask(t, nil)
      end
    end

    #---------------------------------------------------------------------------
    def cycle(list, v) = list[((list.index(v) || -1) + 1) % list.length]
    def on_off(v) = v ? _INTL("On") : _INTL("Off")

    def settings_menu
      last = 0
      loop do
        s = @set
        cmds = [
          _INTL("Hole keys: {1}", { hold: _INTL("hold = cover"), lift: _INTL("hold = lift"), tap: _INTL("tap = flip") }[s[:key_style]]),
          _INTL("Live recording: {1}", s[:live_rec] ? _INTL("always") : _INTL("with Enter")),
          _INTL("Thumbs: {1}", s[:thumbs_invert] ? _INTL("press = uncover") : _INTL("press = cover")),
          _INTL("Blow: {1}", s[:auto_blow] ? _INTL("any hole key") : _INTL("hold {1}", Ocarina.key_label(s[:blow_key]))),
          _INTL("High notes: {1}", s[:italian] ? _INTL("Italian") : _INTL("Asian")),
          _INTL("Hold step: {1} ms", s[:hold_step]),
          _INTL("New note hold: {1} ms", s[:new_hold]),
          _INTL("Ignore slips under: {1} ms", s[:min_note]),
          _INTL("Record rests: {1}", on_off(s[:record_rests])),
          _INTL("Rest after: {1} ms quiet", s[:rest_min]),
          _INTL("Gap between notes: {1} ms", s[:note_gap]),
          _INTL("Volume: {1}%", s[:volume]),
          _INTL("Keys on holes: {1}", on_off(s[:show_keys])),
          _INTL("Change keys..."),
          _INTL("Reset settings"),
          _INTL("Back")
        ]
        last = ask(_INTL("Ocarina settings"), cmds, -1, last)
        case last
        when 0
          s[:key_style] = cycle(%i[hold lift tap], s[:key_style])
          @tap_mask = shown_note.mask
        when 1  then s[:live_rec] = !s[:live_rec]
        when 2  then s[:thumbs_invert] = !s[:thumbs_invert]
        when 3  then s[:auto_blow] = !s[:auto_blow]
        when 4  then s[:italian] = !s[:italian]
        when 5  then s[:hold_step] = cycle(HOLD_STEPS, s[:hold_step])
        when 6  then s[:new_hold] = cycle(NEW_HOLDS, s[:new_hold])
        when 7  then s[:min_note] = cycle(SLIPS, s[:min_note])
        when 8  then s[:record_rests] = !s[:record_rests]
        when 9  then s[:rest_min] = cycle(REST_MINS, s[:rest_min])
        when 10 then s[:note_gap] = cycle(GAPS, s[:note_gap])
        when 11 then s[:volume] = cycle(VOLUMES, s[:volume])
        when 12 then s[:show_keys] = !s[:show_keys]
        when 13 then keys_menu
        when 14
          if ask(_INTL("Put every setting and key back?"), [_INTL("Yes"), _INTL("No")], 2) == 0
            Ocarina.reset_settings
            @set = Ocarina.settings
          end
        else break
        end
      end
      Ocarina.save_settings
      @redraw = true
    end

    def keys_menu
      last = 0
      loop do
        cmds = HOLES.each_with_index.map { |h, i| "#{h[1]}: #{Ocarina.key_label(@set[:keys][i])}" }
        cmds << _INTL("Blow: {1}", Ocarina.key_label(@set[:blow_key]))
        cmds << _INTL("Back")
        last = ask(_INTL("Which key?"), cmds, -1, last)
        break if last.nil? || last < 0 || last > HOLES.length
        k = capture_key(last < HOLES.length ? HOLES[last][1] : _INTL("Blow"))
        next unless k
        old = last < HOLES.length ? @set[:keys][last] : @set[:blow_key]
        # the key was someone else's: they swap
        j = @set[:keys].index(k)
        @set[:keys][j] = old if j
        @set[:blow_key] = old if @set[:blow_key] == k
        last < HOLES.length ? @set[:keys][last] = k : @set[:blow_key] = k
      end
    end

    def capture_key(what)
      @prompt = _INTL("Press a key for {1}  (Esc: cancel)", what)
      @redraw = true
      draw
      Input.update
      loop do
        Graphics.update
        Input.update
        break if Input.triggerex?(:ESCAPE)
        k = BINDABLE.find { |key| @keys_ok.include?(key) && Input.triggerex?(key) }
        if k
          @prompt = nil
          @redraw = true
          return k
        end
      end
      @prompt = nil
      @redraw = true
      nil
    end

    #===========================================================================
    # drawing
    #===========================================================================
    def font(b, big = false)
      b.font.size = big ? 36 : 18
      b.text_offset_y = big ? 8 : 4 if b.respond_to?(:text_offset_y=)
    end

    def text(b, x, y, w, str, color = TEXT, align = 0, big = false)
      font(b, big)
      b.font.color = color
      b.draw_text(x, y, w, big ? 24 : 14, str.to_s, align)
    end

    def fit(b, str, w)
      font(b)
      str = str[0...-1] while str.length > 1 && b.text_size(str).width > w
      str
    end

    def fill_ellipse(b, cx, cy, rx, ry, color)
      (-ry..ry).each do |dy|
        w = (rx * Math.sqrt(1 - (dy.to_f / ry)**2)).round
        b.fill_rect(cx - w, cy + dy, w * 2 + 1, 1, color)
      end
    end

    def circle(b, cx, cy, r, color) = fill_ellipse(b, cx, cy, r, r, color)

    def box(b, x, y, w, h, fill, border = nil)
      b.fill_rect(x, y, w, h, border || fill)
      b.fill_rect(x + 1, y + 1, w - 2, h - 2, fill) if border
    end

    def draw
      @redraw = false
      b = @sprite.bitmap
      b.clear
      b.fill_rect(0, 0, b.width, b.height, BG)
      draw_title(b)
      draw_ocarina(b)
      draw_panel(b)
      draw_strip(b)
      draw_buttons(b)
      if @prompt
        box(b, 10, 120, 300, 40, DARK, ACCENT)
        text(b, 16, 133, 288, @prompt, ACCENT, 1)
      end
    end

    def draw_title(b)
      b.fill_rect(0, 0, b.width, 16, PANEL)
      name = @name.empty? ? _INTL("New song") : @name
      name = _INTL("{1} - {2}", @name, @listen[:owner]) if @listen
      text(b, 4, 1, 200, fit(b, name + (@dirty ? "*" : ""), 196))
      mode = { live: _INTL("LIVE"), listen: _INTL("LISTEN") }[@mode] || _INTL("BUILD")
      text(b, 200, 1, 116, mode, ACCENT, 2)
    end

    def mask_shown
      return @playback[:notes][@playback[:i]]&.mask if @playback && @playback[:i] >= 0 && !@playback[:notes][@playback[:i]].rest
      return @live_shown || live_mask if @mode == :live
      shown_note.mask
    end

    def draw_ocarina(b)
      cx, cy, rx, ry = BODY
      mask = mask_shown || 0
      # the underside strip (the thumbs)
      box(b, 34, 128, 148, 22, CLAY_DARK)
      text(b, 84, 133, 50, _INTL("under"), CLAY_LIGHT, 1)
      # the mouthpiece and the body
      b.fill_rect(2, 64, 26, 20, CLAY_DARK)
      b.fill_rect(3, 65, 24, 18, CLAY)
      b.fill_rect(3, 72, 10, 4, DARK)
      fill_ellipse(b, cx, cy, rx + 1, ry + 1, CLAY_DARK)
      fill_ellipse(b, cx, cy, rx, ry, CLAY)
      fill_ellipse(b, cx - 14, cy - 20, 60, 14, CLAY_LIGHT)    # a shine along the top
      fill_ellipse(b, cx - 10, cy - 15, 62, 14, CLAY)
      HOLES.each_with_index do |h, i|
        _, _, _, x, y, r = h
        cov = Ocarina.covered?(mask, i)
        hov = @hover == [:hole, i] && @mode == :build
        circle(b, x, y, r + 1, hov ? ACCENT : CLAY_DARK)
        circle(b, x, y, r, cov ? COVER : OPEN)
        next unless @set[:show_keys]
        label = Ocarina.key_label(@set[:keys][i])
        if r >= 6
          text(b, x - 10, y - 7, 21, label, cov ? TEXT : DARK, 1)
        else
          text(b, x + r + 1, y - 7, 24, label, DARK)
        end
      end
    end

    def draw_panel(b)
      x = PANEL_X
      w = b.width - x - 2
      box(b, x, 18, w, 132, PANEL)
      n = if @playback && @playback[:i] >= 0
            @playback[:notes][@playback[:i]]
          elsif @mode == :live
            @live ? Note.new(@live[0], ((System.uptime - @live[2]) * 1000).round, false) : nil
          else
            shown_note
          end
      if n.nil?
        text(b, x, 30, w, _INTL("blow: {1}", @set[:auto_blow] ? _INTL("any key") : Ocarina.key_label(@set[:blow_key])), DIM, 1)
      elsif n.rest
        text(b, x, 24, w, _INTL("Rest"), DIM, 1, true)
      else
        i, exact = Ocarina.note_for(n.mask)
        text(b, x, 24, w, (exact ? "" : "~") + NOTE_NAMES[i], ACCENT, 1, true)
        text(b, x, 50, w, _INTL("{1} Hz", Ocarina.freq(i).round), DIM, 1)
      end
      text(b, x, 64, w, _INTL("Hold {1}s", format("%.2f", n.ms / 1000.0)), TEXT, 1) if n
      pos = if playing_index
              _INTL("Playing {1}/{2}", playing_index + 1, @notes.length)
            elsif editing?
              _INTL("Note {1}/{2}", @sel + 1, @notes.length)
            else
              _INTL("New note ({1})", @notes.length + 1)
            end
      text(b, x, 80, w, pos, DIM, 1)
      text(b, x, 94, w, _INTL("Song {1}s", format("%.1f", Ocarina.song_seconds(@notes))), DIM, 1)
      if @listen
        text(b, x, 116, w, _INTL("Space: play"), DIM, 1)
        text(b, x, 130, w, _INTL("Esc: back"), DIM, 1)
      elsif @mode == :live
        if @rec
          text(b, x, 118, w, _INTL("REC"), REC, 1, true) if (Graphics.frame_count / 20).even?
        else
          text(b, x, 116, w, _INTL("Enter: record"), DIM, 1)
          text(b, x, 130, w, _INTL("Tab: build"), DIM, 1)
        end
      else
        text(b, x, 116, w, _INTL("Enter: save"), DIM, 1)
        text(b, x, 130, w, _INTL("Tab: live"), DIM, 1)
      end
    end

    def draw_strip(b)
      slots = @notes.length + (@listen ? 0 : 1)
      @first = @sel - BOXES + 1 if @sel >= @first + BOXES && !playing_index
      @first = @sel if @sel < @first && !playing_index
      @first = @first.clamp(0, [slots - BOXES, 0].max)
      BOXES.times do |j|
        k = @first + j
        break if k >= slots
        x = 3 + j * (BOX_W + 1)
        y = STRIP_Y
        border = if k == playing_index then ACCENT
                 elsif k == @sel then SEL
                 elsif @hover == [:box, j] then DIM
                 end
        box(b, x, y, BOX_W, BOX_H, PANEL, border)
        if k == @notes.length
          text(b, x, y + 12, BOX_W, "+", DIM, 1, true)
          next
        end
        n = @notes[k]
        if n.rest
          text(b, x, y + 8, BOX_W, _INTL("rest"), DIM, 1)
        else
          draw_mini(b, x + 2, y + 2, n.mask)
          i, exact = Ocarina.note_for(n.mask)
          text(b, x, y + 23, BOX_W, (exact ? "" : "~") + NOTE_NAMES[i], TEXT, 1)
        end
        text(b, x, y + 35, BOX_W, format("%.2f", n.ms / 1000.0), DIM, 1)
      end
      text(b, 0, STRIP_Y - 1, 8, "<", ACCENT) if @first > 0
      text(b, b.width - 8, STRIP_Y - 1, 8, ">", ACCENT) if @first + BOXES < slots
    end

    # a little ocarina: the tab of one note
    def draw_mini(b, x, y, mask)
      sx = 34.0 / 200
      sy = 20.0 / 120
      cx, cy, rx, ry = BODY
      fill_ellipse(b, x + ((cx - 4) * sx).round, y + ((cy - 36) * sy).round, (rx * sx).round, (ry * sy).round, CLAY)
      HOLES.each_with_index do |h, i|
        px = x + ((h[3] - 4) * sx).round
        py = y + ((h[4] - 36) * sy).round
        py += 1 if i == LT || i == RT
        s = h[5] < 6 ? 1 : 2
        b.fill_rect(px - 1, py - 1, s + 1, s + 1, Ocarina.covered?(mask, i) ? COVER : OPEN)
      end
    end

    def draw_buttons(b)
      buttons.each_with_index do |row, r|
        row.each_with_index do |btn, c|
          next unless btn
          x = 2 + c * (BTN_W + 2)
          y = BTN_Y + r * (BTN_H + 2)
          hov = @hover == [:button, btn[1]]
          on = (btn[1] == :record && @rec) || (btn[1] == :rest && @mode == :build && shown_note.rest)
          box(b, x, y, BTN_W, BTN_H, hov ? PANEL_HI : PANEL, on ? REC : (hov ? ACCENT : DIM))
          text(b, x, y + 5, BTN_W, btn[0], on ? REC : TEXT, 1)
        end
      end
    end
  end
end
