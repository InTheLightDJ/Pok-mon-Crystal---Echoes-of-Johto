#===============================================================================
# Blood Gengar (server: handlers/blood_gengar.js). Blood Darkrai's minion: he
# roams (BloodWanderer, 011_BloodRotomHoOh.rb) draining Ghost Town's ghosts, the
# Ghost Guy and Ghost Girl, and AFK players' teams; at 100k HP he calls Blood
# Cresselia out in Ghost Town (and she ends him). Only players who see Blood
# Darkrai see him (BLOOD_SEE_BADGES badges).
#
# Battle: anything hurts him, but no more than BLOOD_GENGAR_TURN_CAP of his
# shared HP a turn. Only a Blood Ball holds him.
#
# The rest of it (all from the server):
#   blood_gengar_say    lines over heads: gengar / dusknoir / guy / girl / cres / a town ghost's event id
#                       (Blood Dusknoir, 026_BloodDusknoir.rb, shares all of these: one of them is out at a time)
#   blood_gengar_bars   HP bars over them for a few seconds
#   blood_gengar_ghosts the town ghosts he's drained: gone from Ghost Town (map 510)
#   blood_gengar_drain / _stop / _done   he's behind you, draining your team; done:
#                       every Pokémon faints and you white out
#===============================================================================
BLOOD_GENGAR_SPECIES    = :BLOODGENGAR
BLOOD_GENGAR_MOVES      = [:SHADOWBALL, :SLUDGEBOMB, :HYPNOSIS, :DREAMEATER]
BLOOD_GENGAR_MOVE_SPEED = 3        # must match MS_PER_TILE 250 (server)
BLOOD_GENGAR_TURN_CAP   = 250      # must match TURN_CAP (server)
BLOOD_GENGAR_TOWN       = 510
BLOOD_GENGAR_BAR_SECS   = 8.0

class Battle::BloodGengarEncounter < Battle::BloodMewtwoEncounter
  def net; "blood_gengar"; end
  def weaknesses; []; end
  def open_damage?; true; end
  def damage_cap; BLOOD_GENGAR_TURN_CAP; end
  def wounds_text(boss); _INTL("{1} cackles! The rest of that sank into the dark!", boss.pbThis); end
  def defeat_text(by); _INTL("{1} brought {2} down!", by, @boss_name); end
  def elsewhere_text; _INTL("Other trainers are draining {1} too!", @boss_name); end
end

BloodGengar = BloodWanderer.new("blood_gengar", BLOOD_GENGAR_SPECIES, "Blood Gengar", BLOOD_GENGAR_MOVES,
                                BLOOD_GENGAR_MOVE_SPEED, ["Followers/BLOODGENGAR", "Followers/GENGAR"],
                                Battle::BloodGengarEncounter,
                                proc { $player && $player.badge_count >= BLOOD_SEE_BADGES })

module BloodGengarFx
  @queue   = []     # [at, who, text, life]
  @bubbles = []
  @bars    = {}     # who => { bar:, ratio:, until: }
  @killed  = []     # town ghosts (event ids on 510) he's drained
  @hidden  = []     # the ones this map has erased
  @drain   = nil    # { start, ms, base: [[pkmn, hp]] }
  @whiteout = false
  @drainer  = nil   # who drained them (Blood Gengar / Blood Dusknoir: the server says)
  @next_flash = 0

  class << self
    def sees?; $player && $player.badge_count >= BLOOD_SEE_BADGES; end

    # [character, sprite] for a speaker (nil: not on this map)
    def target(who)
      obj = case who.to_s
            when "gengar" then BloodGengar
            when "dusknoir" then (defined?(BloodDusknoir) ? BloodDusknoir : nil)
            when "guy"    then (defined?(GhostTrainer) ? GhostTrainer : nil)
            when "girl"   then (defined?(GhostGirl) ? GhostGirl : nil)
            when "cres"   then (defined?(BloodCresselia) ? BloodCresselia : nil)
            end
      if obj
        c = obj.instance_variable_get(:@char)
        s = obj.instance_variable_get(:@sprite)
        return nil unless c && c.map == $game_map
        return [c, s]
      end
      ev = $game_map&.events&.[](who.to_i)
      return nil unless ev && !ev.instance_variable_get(:@erased) && !ev.character_name.to_s.empty?
      [ev, nil]
    end

    #---------------------------------------------------------------------------
    # From the server
    #---------------------------------------------------------------------------
    def say(d)
      return unless sees? && $game_map && d["map_id"].to_i == $game_map.map_id
      t = [System.uptime, (@queue.last&.first || 0)].max + 0.2
      Array(d["lines"]).each do |who, text|
        JackBubble.pieces(text.to_s).each do |piece|
          life = JackBubble.life_for(piece)
          @queue << [t, who, piece, life]
          t += life + 0.15
        end
      end
    end

    def bars(d)
      return unless sees? && $game_map && d["map_id"].to_i == $game_map.map_id
      (d["bars"] || {}).each do |who, v|
        hp, max = v.map(&:to_i)
        e = (@bars[who] ||= {})
        e[:ratio] = hp.to_f / [max, 1].max
        e[:until] = System.uptime + BLOOD_GENGAR_BAR_SECS
        s = target(who)&.last
        s.flash(Color.new(255, 40, 40, 200), 10) if s && !s.disposed?
      end
    end

    def ghosts(d)
      @killed = Array(d["killed"]).map(&:to_i)
      apply_ghosts
    end

    def drain(d)
      return if !sees? || $game_temp.in_battle
      party = $player.party.reject(&:egg?)
      @drain = { start: System.uptime, ms: [d["ms"].to_i, 1000].max, base: party.map { |p| [p, p.hp] } }
      @next_flash = 0
    end

    def drain_stop(_d); @drain = nil; end

    def drain_done(d)
      return unless sees?
      @drain = nil
      @drainer = d["name"]
      $player.party.each { |p| p.hp = 0 unless p.egg? }
      @whiteout = true
    end

    #---------------------------------------------------------------------------
    # Every frame
    #---------------------------------------------------------------------------
    def tick
      return clear_all unless $scene.is_a?(Scene_Map) && $game_map
      tick_bubbles
      tick_bars
      tick_drain
      tick_whiteout
    rescue StandardError => e
      echoln("[BloodGengar] #{e.message}") if $DEBUG
    end

    def tick_bubbles
      now = System.uptime
      while (q = @queue.first) && q[0] <= now
        @queue.shift
        tgt = target(q[1])
        @bubbles << JackBubble.new(tgt[0], q[2], q[3]) if tgt
      end
      @bubbles.each(&:update)
      @bubbles.reject!(&:disposed?)
    end

    def tick_bars
      vp = Spriteset_Map.viewport
      now = System.uptime
      @bars.each do |who, e|
        tgt = target(who)
        if now > e[:until] || !tgt || !tgt[1] || tgt[1].disposed? || !vp
          e[:bar]&.dispose
          e[:bar] = nil
          next
        end
        e[:bar] ||= BloodBossHpBar.new(vp)
        e[:bar].update(tgt[1], tgt[0], e[:ratio])
      end
      @bars.reject! { |_, e| now > e[:until] }
    end

    # the drain: their team's HP sinks to nothing over its time (moving stops it: the server)
    def tick_drain
      return unless @drain
      t = ((System.uptime - @drain[:start]) * 1000.0 / @drain[:ms]).clamp(0.0, 1.0)
      @drain[:base].each { |p, hp| p.hp = [(hp * (1 - t)).floor, p.hp].min unless p.egg? }
      if System.uptime >= @next_flash
        @next_flash = System.uptime + 2.0
        $game_screen.start_flash(Color.new(120, 0, 140, 90), 12)
      end
    end

    def tick_whiteout
      return unless @whiteout
      return if $game_temp.in_battle || $game_temp.in_menu || $game_temp.message_window_showing ||
                pbMapInterpreterRunning? || $game_player.moving?
      @whiteout = false
      pbMessage(_INTL("{1} drank the life out of your Pokémon...", @drainer || "Blood Gengar"))
      pbStartOver
    end

    # Ghost Town: the drained ones are gone; the ones he's let go (back again) come back
    def apply_ghosts
      return unless $game_map && $game_map.map_id == BLOOD_GENGAR_TOWN
      want = sees? ? @killed : []
      (@hidden - want).each do |id|
        ev = $game_map.events[id]
        next unless ev
        ev.instance_variable_set(:@erased, false)
        ev.refresh
      end
      want.each do |id|
        ev = $game_map.events[id]
        ev.erase if ev && !ev.instance_variable_get(:@erased)
      end
      @hidden = want.dup
    end

    def entered_map
      @hidden = []
      @queue.clear
      clear_all
      apply_ghosts
    end

    def clear_all
      @bubbles.each(&:dispose)
      @bubbles.clear
      @bars.each_value { |e| e[:bar]&.dispose; e[:bar] = nil }
    end
  end
end

NetworkClient.on("blood_gengar_say")        { |d| BloodGengarFx.say(d) }
NetworkClient.on("blood_gengar_bars")       { |d| BloodGengarFx.bars(d) }
NetworkClient.on("blood_gengar_ghosts")     { |d| BloodGengarFx.ghosts(d) }
NetworkClient.on("blood_gengar_drain")      { |d| BloodGengarFx.drain(d) }
NetworkClient.on("blood_gengar_drain_stop") { |d| BloodGengarFx.drain_stop(d) }
NetworkClient.on("blood_gengar_drain_done") { |d| BloodGengarFx.drain_done(d) }

EventHandlers.add(:on_enter_map, :blood_gengar, proc { |_old_map_id|
  BloodGengar.destroy_sprite
  BloodGengarFx.entered_map
})
EventHandlers.add(:on_frame_update, :blood_gengar, proc {
  BloodGengar.tick
  BloodGengarFx.tick
})
