#===============================================================================
# Ocarina - a 12-hole alto C ocarina (range A4..F6): a note-by-note song
# builder ("tabs") and a live keyboard instrument.
#   001 the holes, fingerings, songs and settings (saved in the save folder)
#   002 the sound (Audio/BGS/Ocarina: one looping OGG per note)
#   003 the screen
#   004 the script calls (pbOcarina...)
#
# The fingerings are the usual 12-hole alto C chart (Asian system: 8 finger
# holes on top, 2 thumb holes underneath, 2 small sub-holes beside the
# middle-finger holes; both sub-holes closed = low A, one = B flat / B).
# Any other combination still makes a sound: an ocarina's pitch only depends
# on how much hole area is open (it's a Helmholtz resonator), so odd
# fingerings are worked out from each hole's AREA and rounded to the nearest
# note (shown with a "~").
#===============================================================================
module Ocarina
  # bit => [id, name, default key, x, y, radius, open area]
  # (x, y: where it's drawn on the screen; the thumbs are on the underside strip)
  HOLES = [
    [:LI, "L index",  :Q,  50,  60, 9, 0.617],
    [:LM, "L middle", :W,  74,  52, 9, 1.040],
    [:LR, "L ring",   :E,  98,  50, 8, 0.825],
    [:LP, "L pinky",  :R, 121,  55, 7, 1.100],
    [:RI, "R index",  :U,  94, 100, 9, 0.655],
    [:RM, "R middle", :I, 118, 104, 9, 0.275],
    [:RR, "R ring",   :O, 142, 102, 8, 0.463],
    [:RP, "R pinky",  :P, 164,  94, 7, 0.368],
    [:LT, "L thumb",  :N,  62, 139, 9, 1.470],
    [:RT, "R thumb",  :C, 152, 139, 9, 1.853],
    [:SL, "L sub",    :S,  83,  70, 4, 0.292],
    [:SR, "R sub",    :K, 127,  87, 4, 0.1225]
  ]
  LI, LM, LR, LP, RI, RM, RR, RP, LT, RT, SL, SR = (0...12).to_a
  ALL = (1 << 12) - 1
  RIGHT4 = [RI, RM, RR, RP]
  SUBS = [SL, SR]

  NOTE_NAMES = %w[A4 A#4 B4 C5 C#5 D5 D#5 E5 F5 F#5 G5 G#5 A5 A#5 B5 C6 C#6 D6 D#6 E6 F6]
  NOTE_FILES = %w[A4 As4 B4 C5 Cs5 D5 Ds5 E5 F5 Fs5 G5 Gs5 A5 As5 B5 C6 Cs6 D6 Ds6 E6 F6]

  # note => the holes that are OPEN ([system] when Asian/Italian differ)
  CHART = [
    ["A4",  []],
    ["A#4", [SR]],
    ["B4",  [SL]],
    ["C5",  SUBS],
    ["C#5", SUBS + [RM]],
    ["D5",  SUBS + [RP]],
    ["D#5", SUBS + [RR]],
    ["E5",  SUBS + [RP, RR]],
    ["F5",  SUBS + [RP, RR, RM]],
    ["F#5", SUBS + [RP, RR, RI]],
    ["G5",  SUBS + RIGHT4],
    ["G#5", SUBS + [RI, RM, RR, LR]],
    ["A5",  SUBS + RIGHT4 + [LR]],
    ["A#5", SUBS + [RI, RM, RR, LR, LM]],
    ["B5",  SUBS + RIGHT4 + [LR, LM]],
    ["C6",  SUBS + RIGHT4 + [LR, LM, LI]],
    ["C#6", SUBS + [RI, RM, LR, LM, LI, LT]],
    ["D6",  SUBS + RIGHT4 + [LR, LM, LI, LT]],
    ["D#6", SUBS + RIGHT4 + [LR, LI, LT, RT], :asian],
    ["D#6", SUBS + RIGHT4 + [LR, LI, LT, LP], :italian],
    ["E6",  SUBS + RIGHT4 + [LR, LM, LI, LT, RT], :asian],    # only the L pinky down
    ["E6",  SUBS + RIGHT4 + [LR, LM, LI, LT, LP], :italian],  # only the R thumb down
    ["F6",  (0...12).to_a]
  ]

  Note = Struct.new(:mask, :ms, :rest)   # mask: the COVERED holes

  KEY_LABELS = { SPACE: "Spc", SEMICOLON: ";", APOSTROPHE: "'", COMMA: ",", PERIOD: ".", SLASH: "/",
                 MINUS: "-", EQUALS: "=", LEFTBRACKET: "[", RIGHTBRACKET: "]", BACKSLASH: "\\", GRAVE: "`",
                 LSHIFT: "LSh", RSHIFT: "RSh", LCTRL: "LCt", RCTRL: "RCt", LALT: "LAl", RALT: "RAl" }
  # keys that can be given to a hole / the blow (not the screen's own keys)
  BINDABLE = (("A".."Z").to_a + ("0".."9").to_a + ("0".."9").map { |d| "N#{d}" } +
              %w[SEMICOLON APOSTROPHE COMMA PERIOD SLASH MINUS EQUALS LEFTBRACKET RIGHTBRACKET BACKSLASH GRAVE
                 SPACE LSHIFT RSHIFT LCTRL RCTRL LALT RALT] + (0..9).map { |d| "KP_#{d}" }).map(&:to_sym)

  DEFAULTS = {
    keys:          HOLES.map { |h| h[2] },
    blow_key:      :SPACE,
    thumbs_invert: false,   # true: thumbs rest covered, pressing the key lifts them
    key_style:     :hold,   # LIVE hole keys - :hold held = covered; :lift all rest covered,
                            # held = lifted; :tap a tap flips the hole (fewest keys held at once:
                            # most keyboards can't hold 10+ keys together)
    live_rec:      true,    # LIVE records everything played (Enter pauses / resumes)
    auto_blow:     false,   # true: it sounds whenever a hole key is held (no blow key)
    italian:       false,   # the high D#/E fingerings
    hold_step:     50,      # ms, Up/Down
    new_hold:      500,     # ms, a new note's hold time
    min_note:      60,      # ms: recorded notes shorter than this are finger slips
    record_rests:  true,
    rest_min:      150,     # ms of silence before a rest is recorded
    note_gap:      25,      # ms of silence between notes when a song plays
    volume:        80,
    show_keys:     true
  }
  SONGS_FILE    = "ocarina_songs.txt"
  LIVE_TAKE     = "Last live take"     # every LIVE recording is also kept under this name
  SETTINGS_FILE = "ocarina_settings.dat"
  MIN_HOLD = 50
  MAX_HOLD = 10_000

  class << self
    def mask_of(holes) = holes.sum { |h| 1 << h }
    def covered_except(holes) = ALL & ~mask_of(holes)
    def covered?(mask, hole) = mask[hole] == 1
    def freq(i) = 440.0 * (2**(i / 12.0))

    # the chart: covered mask => note index (both systems); and per note its fingering
    def lookup
      @lookup ||= begin
        h = {}
        CHART.each { |name, open, _| h[covered_except(open)] ||= NOTE_NAMES.index(name) }
        h
      end
    end

    def fingering(i, italian = settings[:italian])
      name = NOTE_NAMES[i]
      rows = CHART.select { |n, _, _| n == name }
      row = rows.find { |r| r[2].nil? || r[2] == (italian ? :italian : :asian) } || rows.first
      covered_except(row[1])
    end

    # covered mask => [note index, on the chart?]
    def note_for(mask)
      i = lookup[mask]
      return [i, true] if i
      area = 0.0
      HOLES.each_with_index { |h, b| area += h[6] unless covered?(mask, b) }
      [(6 * Math.log2(1 + area)).round.clamp(0, NOTE_NAMES.length - 1), false]
    end

    def key_label(sym)
      return "-" unless sym
      KEY_LABELS[sym] || sym.to_s.sub(/\AKP_/, "K").sub(/\AN(\d)\z/, '\1')
    end

    #---------------------------------------------------------------------------
    # files (in the save folder, beside the save file)
    def path(file) = File.join((RTP.getSaveFolder rescue nil) || ".", file)

    def settings
      return @settings if @settings
      s = nil
      begin
        s = Marshal.load(File.binread(path(SETTINGS_FILE))) if File.exist?(path(SETTINGS_FILE))
      rescue StandardError
        s = nil
      end
      @settings = DEFAULTS.merge(s.is_a?(Hash) ? s : {})
      @settings[:keys] = DEFAULTS[:keys].dup unless @settings[:keys].is_a?(Array) && @settings[:keys].length == HOLES.length
      @settings
    end

    def save_settings
      File.binwrite(path(SETTINGS_FILE), Marshal.dump(settings))
    rescue StandardError => e
      echoln("[Ocarina] settings not saved: #{e.message}") if $DEBUG
    end

    def reset_settings
      @settings = Marshal.load(Marshal.dump(DEFAULTS))
      save_settings
    end

    # songs: name => [Note, ...] (insertion order). One line a song:
    #   name<TAB>tok tok ...   tok = "<covered mask, hex>:<ms>" or "R:<ms>" (a rest)
    def songs
      return @songs if @songs
      @songs = {}
      file = path(SONGS_FILE)
      if File.exist?(file)
        File.read(file, encoding: "UTF-8").each_line do |line|
          line = line.chomp
          next if line.empty? || line.start_with?("#")
          name, toks = line.split("\t", 2)
          next if name.nil? || name.empty?
          @songs[name] = (toks || "").split(" ").filter_map { |t| parse_token(t) }
        end
      end
      @songs
    rescue StandardError => e
      echoln("[Ocarina] songs not read: #{e.message}") if $DEBUG
      @songs ||= {}
    end

    def parse_token(t)
      a, b = t.split(":", 2)
      ms = b.to_i.clamp(MIN_HOLD, MAX_HOLD)
      return Note.new(ALL, ms, true) if a.upcase == "R"
      return nil unless a =~ /\A[0-9a-fA-F]{1,3}\z/
      Note.new(a.to_i(16) & ALL, ms, false)
    end

    def token(n) = n.rest ? "R:#{n.ms}" : format("%03x:%d", n.mask, n.ms)

    def clean_name(name) = name.to_s.gsub(/[\t\r\n]/, " ").strip[0, 24]

    def save_songs
      out = +"# Echoes of Johto - ocarina songs (name<TAB>notes; note = covered holes hex:ms, R:ms = rest)\n"
      songs.each { |name, notes| out << name << "\t" << notes.map { |n| token(n) }.join(" ") << "\n" }
      File.write(path(SONGS_FILE), out)
      true
    rescue StandardError => e
      echoln("[Ocarina] songs not saved: #{e.message}") if $DEBUG
      false
    end

    def store_song(name, notes)
      songs[name] = notes.map(&:dup)
      save_songs
    end

    def delete_song(name)
      songs.delete(name)
      save_songs
    end

    def song_seconds(notes) = notes.sum(&:ms) / 1000.0
  end
end
