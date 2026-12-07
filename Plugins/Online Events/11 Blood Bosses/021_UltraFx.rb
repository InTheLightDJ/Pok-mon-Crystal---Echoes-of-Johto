#===============================================================================
# Each Ultra Beast its own way, while it's on your map (016_GhostTown.rb has
# the beasts; the server, ultra_beasts.js FX, makes some blows reach further
# and has Stakataka build walls: 020_UltraRubble.rb draws them):
#   Xurkitree:   the lights go out (the screen goes dark), lightning flashes
#   Celesteela:  a burning sky; wild Pokémon here may already be burned
#   Naganadel:   a poison haze; wild Pokémon here may already be poisoned
#   Nihilego:    takes over the nearest person; talk to them and its toxin
#                gets your lead Pokémon (poisoned or confused)
#   Buzzwole:    pounds the ground (the screen shakes now and then)
#   Pheromosa:   far too fast to catch on foot (on a Bicycle you can)
#   Blacephalon: its blows explode; Kartana's slash; Guzzlord's bite
#===============================================================================
ULTRA_FX_OVERLAY = {        # species => [r, g, b, alpha] over the map (the first one here wins)
  XURKITREE:  [0, 0, 24, 170],
  CELESTEELA: [255, 90, 0, 55],
  NAGANADEL:  [120, 0, 170, 60],
  NIHILEGO:   [70, 120, 255, 35],
}
ULTRA_FX_STATUS  = { CELESTEELA: :BURN, NAGANADEL: :POISON }   # wild Pokémon on its map...
ULTRA_FX_STATUS_CHANCE = 35                                     # ...this % of the time
ULTRA_FX_POSSESS_REACH = 8                                      # Nihilego: a person this close

module UltraBeasts
  class << self
    attr_reader :beasts
  end
end

module UltraFx
  @overlay   = nil     # the sprite over the map
  @alpha     = 0.0
  @color     = nil
  @next_bolt = 0
  @next_pound = 0
  @possessed = nil     # [map id, event id]
  @talk      = false   # the player talked to the possessed one
  @last_pick = 0

  class << self
    def here
      return [] unless $game_map && UltraBeasts.beasts
      UltraBeasts.beasts.values.select { |b| b[:map_id] == $game_map.map_id }
    end
    def here?(species); here.any? { |b| b[:species] == species }; end
    def se(name, vol = 80); pbSEPlay(name, vol) if FileTest.audio_exist?("Audio/SE/#{name}"); end

    def tick
      unless $scene.is_a?(Scene_Map) && UltraBeasts.online?
        fade_out_now
        unpossess
        return
      end
      list = here
      species = list.map { |b| b[:species] }
      overlay(species)
      now = System.unscaled_uptime
      if species.include?(:XURKITREE) && now >= @next_bolt
        @next_bolt = now + 2 + rand * 3
        $game_screen.start_flash(Color.new(255, 255, 210, 200), 6)
        se("Anim/Thunder9", 60)
      end
      if species.include?(:BUZZWOLE) && now >= @next_pound
        @next_pound = now + 6 + rand * 3
        $game_screen.start_shake(4, 7, 12)
        se("Anim/Earth4", 60)
      end
      possess(list.find { |b| b[:species] == :NIHILEGO }, now)
      talked if @talk
    rescue StandardError => e
      echoln("[UltraFx] #{e.message}")
    end

    #---------------------------------------------------------------------------
    # the tint over the map
    def overlay(species)
      want = ULTRA_FX_OVERLAY.keys.find { |s| species.include?(s) }
      if want
        @color = ULTRA_FX_OVERLAY[want]
        @alpha = [@alpha + 4, @color[3]].min
      else
        @alpha = [@alpha - 4, 0].max
      end
      if @alpha <= 0
        dispose_overlay
        return
      end
      vp = Spriteset_Map.viewport
      return unless vp
      if !@overlay || @overlay.disposed? || @overlay.viewport != vp
        dispose_overlay
        @overlay = Sprite.new(vp)
        @overlay.bitmap = Bitmap.new(Graphics.width, Graphics.height)
        @overlay.z = 9_000
        @drawn = nil
      end
      if @drawn != @color
        @drawn = @color
        @overlay.bitmap.fill_rect(0, 0, Graphics.width, Graphics.height, Color.new(*@color[0, 3], 255))
      end
      @overlay.opacity = @alpha
    end
    def dispose_overlay
      return unless @overlay
      @overlay.bitmap&.dispose unless @overlay.disposed?
      @overlay.dispose unless @overlay.disposed?
      @overlay = nil
    end
    def fade_out_now; @alpha = 0; dispose_overlay; end

    #---------------------------------------------------------------------------
    # Nihilego: the nearest person to it is taken over (flickers)
    def possess(b, now)
      unless b
        unpossess
        return
      end
      if now - @last_pick >= 2
        @last_pick = now
        bx, by = UltraBeasts.position(b)[0, 2]
        best = $game_map.events.values.select { |ev|
          !ev.character_name.to_s.empty? && !ev.instance_variable_get(:@erased) && ev.trigger == 0 &&
            (ev.x - bx).abs + (ev.y - by).abs <= ULTRA_FX_POSSESS_REACH
        }.min_by { |ev| (ev.x - bx).abs + (ev.y - by).abs }
        key = best ? [$game_map.map_id, best.id] : nil
        if key != @possessed
          unpossess
          @possessed = key
        end
      end
      ev = possessed_event
      ev.opacity = 150 + (105 * (0.5 + 0.5 * Math.sin(now * 8))).to_i if ev
    end
    def possessed_event
      return nil unless @possessed && $game_map && $game_map.map_id == @possessed[0]
      $game_map.events[@possessed[1]]
    end
    def unpossess
      ev = possessed_event
      ev.opacity = 255 if ev
      @possessed = nil
    end
    def possessed?(ev); @possessed && ev.map_id == @possessed[0] && ev.id == @possessed[1]; end
    def talk!; @talk = true; end

    def talked
      return if $game_system.map_interpreter.running? || $game_temp.message_window_showing || $game_temp.in_menu
      @talk = false
      pkmn = $player.first_able_pokemon
      pbMessage(_INTL("...The person turns. Their eyes are glowing, and they don't seem to see you at all."))
      se("Anim/PoisonGas")
      return pbMessage(_INTL("Something cold brushes past you... and is gone.")) unless pkmn
      if pkmn.status == :NONE && !pkmn.hasType?(:POISON) && !pkmn.hasType?(:STEEL)
        pkmn.status = :POISON
        pkmn.statusCount = 0
        pbMessage(_INTL("A toxin seeps out of them!\n{1} was poisoned!", pkmn.name))
      else
        pbMessage(_INTL("A toxin seeps out of them... but {1} shook it off!", pkmn.name))
      end
    end

    #---------------------------------------------------------------------------
    # a blow on this map (after UltraBeasts.hit): who struck it
    def hit(d)
      return unless $game_map&.map_id == d["map_id"].to_i && $scene.is_a?(Scene_Map)
      victim = UltraBeasts.beasts[d["id"].to_i]
      by = d["by"].to_s
      if by == "Blacephalon" || (victim && victim[:species] == :BLACEPHALON)
        $game_screen.start_flash(Color.new(255, 160, 60, 220), 8)
        $game_screen.start_shake(9, 9, 18)
        se("Anim/Explosion", 70)
      elsif by == "Kartana"
        se("Anim/Slash", 70)
      elsif by == "Guzzlord"
        se("Anim/Bite", 70)
      end
    end

    # Pheromosa: a battle only on a Bicycle
    def too_fast?(b)
      return false unless b && b[:species] == :PHEROMOSA
      return false if $PokemonGlobal&.bicycle
      pbMessage(_INTL("Pheromosa darted away before you were even close!\nIt's far too fast to catch on foot..."))
      true
    end

    # wild Pokémon on Celesteela's / Naganadel's map
    def wild_status(pkmn)
      return unless pkmn && pkmn.status == :NONE && UltraBeasts.online?
      st = ULTRA_FX_STATUS.find { |s, _| here?(s) }&.last
      return unless st && rand(100) < ULTRA_FX_STATUS_CHANCE
      return if st == :BURN && pkmn.hasType?(:FIRE)
      return if st == :POISON && (pkmn.hasType?(:POISON) || pkmn.hasType?(:STEEL))
      pkmn.status = st
    end
  end
end

# hooks into 016_GhostTown.rb's UltraBeasts
module UltraBeasts
  class << self
    alias _ultra_fx_hit hit
    def hit(d)
      _ultra_fx_hit(d)
      UltraFx.hit(d)
    end

    alias _ultra_fx_start_battle start_battle
    def start_battle(id)
      return if UltraFx.too_fast?(@beasts[id])
      _ultra_fx_start_battle(id)
    end
  end
end

class Game_Event
  alias _ultra_fx_start start
  def start
    if UltraFx.possessed?(self)
      UltraFx.talk!
      return
    end
    _ultra_fx_start
  end
end

EventHandlers.add(:on_frame_update, :ultra_fx, proc { UltraFx.tick })
EventHandlers.add(:on_wild_pokemon_created, :ultra_fx, proc { |pkmn| UltraFx.wild_status(pkmn) })
EventHandlers.add(:on_enter_map, :ultra_fx, proc { |_old| UltraFx.unpossess })
