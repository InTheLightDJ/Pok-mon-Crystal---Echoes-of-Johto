#===============================================================================
# The Poipole Egg (server: ultra_beasts.js). A long Ultra Beast rampage with
# most of them still out after half an hour leaves an item ball in the Ghost
# Prison (map 90) for two hours, for everyone. The first to step on it gets
# the Egg (the server says who; blood_loot.js hands it over: 006_BloodLoot.rb
# calls PoipoleEgg.hand_over).
#   poipole_egg { active, map_id, x, y, ends_in_ms, by }   poipole_egg_result { ok }
#===============================================================================
POIPOLE_EGG_STEPS = 10_240     # its own data's are longer; this is plenty

module PoipoleEgg
  @egg    = nil     # { map_id, x, y }
  @sprite = nil
  @char   = nil
  @asked  = false   # stepped on it: waiting for the server

  class << self
    def receive(d)
      @egg = d["active"] ? { map_id: d["map_id"].to_i, x: d["x"].to_i, y: d["y"].to_i } : nil
      @asked = false unless @egg
      dispose_sprite
    end

    def here?
      @egg && $game_map && $game_map.map_id == @egg[:map_id] && $scene.is_a?(Scene_Map)
    end

    def tick
      unless here? && !@asked
        dispose_sprite
        return
      end
      draw
      return if $game_system.map_interpreter.running? || $game_player.moving?
      take if $game_player.x == @egg[:x] && $game_player.y == @egg[:y]
    end

    def take
      @asked = true
      dispose_sprite
      NetworkClient.send_msg({ action: "poipole_egg_take" })
    end

    def result(d)
      ok = d["ok"]
      @asked = false
      @egg = nil if ok
      pbMessage(_INTL("...it fizzled away to nothing before you could pick it up.")) unless ok
    end

    # (006_BloodLoot.rb) the server's said it's theirs
    def hand_over(_d)
      pbMessage(_INTL("There's an Egg here, humming quietly to itself... It's strangely warm."))
      egg = Pokemon.new(:POIPOLE, Settings::EGG_LEVEL)
      egg.name = _INTL("Egg")
      egg.steps_to_hatch = POIPOLE_EGG_STEPS
      egg.obtain_text = _INTL("Ghost Prison")
      egg.calc_stats
      pbMessage(_INTL("\\me[Egg get]{1} received an Egg!", $player.name))
      if $player.party_full?
        $PokemonStorage.pbStoreCaught(egg)
        pbMessage(_INTL("The Egg was sent to the PC."))
      else
        $player.party.push(egg)
      end
    end

    def draw
      vp = Spriteset_Map.viewport
      return unless vp
      if !@sprite || @sprite.disposed? || @sprite.viewport != vp
        dispose_sprite
        full = RPG::Cache.character("Items-02_C", 0)
        cw = full.width / 4
        ch = full.height / 4
        @sprite = Sprite.new(vp)
        @sprite.bitmap = Bitmap.new(cw, ch)
        @sprite.bitmap.blt(0, 0, full, Rect.new(0, ch, cw, ch))   # col 0, row 1: the ball
        @sprite.ox = cw / 2
        @sprite.oy = ch
        @ch = ch
        @char = ItemBallCharacter.new(@egg[:x], @egg[:y])
      end
      @sprite.x = @char.screen_x
      @sprite.y = @char.screen_y
      @sprite.z = @char.screen_z(@ch)
    end

    def dispose_sprite
      return unless @sprite
      @sprite.bitmap&.dispose unless @sprite.disposed?
      @sprite.dispose unless @sprite.disposed?
      @sprite = nil
      @char = nil
    end
  end
end

NetworkClient.on("poipole_egg")        { |d| PoipoleEgg.receive(d) }
NetworkClient.on("poipole_egg_result") { |d| PoipoleEgg.result(d) }
EventHandlers.add(:on_frame_update, :poipole_egg, proc { PoipoleEgg.tick })
