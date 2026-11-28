#===============================================================================
# Blood Rotom and Blood Ho-Oh (server: handlers/blood_rotom.js, blood_hooh.js,
# both on handlers/blood_wanderer.js)
#
# Blood Rotom: a jackpot on a Jackpot Machine wakes him (the only way he comes).
#   He roams the routes and towns. Nothing hurts him but Electric-type moves.
# Blood Ho-Oh: in the Bell Tower while Shadow Lugia is out (the Scavenger
#   Hunt's boss), gone when it is (and Blood Lugia rises). He gets around the
#   tower on foot and by its stairs and warp tiles. Nothing hurts him but
#   Dark-type moves.
#
# Everyone sees both (no release). Standing on the same tile starts the battle.
# Each weakness hit takes 1/10 of the boss's HP ("Weaknesses" in
# 001_BloodMewtwo.rb), shared by everyone (the server's HP); at 0 it's beaten
# for everyone. Only a Blood Ball can catch it (the first catch wins).
#===============================================================================
BLOOD_ROTOM_SPECIES    = :BLOODROTOM
BLOOD_ROTOM_MOVES      = [:DISCHARGE, :SHADOWBALL, :WILLOWISP, :THUNDERWAVE]
BLOOD_ROTOM_MOVE_SPEED = 3       # 0.25 s a tile: must match msPerTile (250) in blood_rotom.js
BLOOD_HOOH_SPECIES     = :BLOODHOOH
BLOOD_HOOH_MOVES       = [:SACREDFIRE, :BRAVEBIRD, :EXTRASENSORY, :SUNNYDAY]
BLOOD_HOOH_MOVE_SPEED  = 3       # 0.25 s a tile: must match MS_PER_TILE (250) in blood_hooh.js

# A blood boss the server moves around (its plan: like Blood Meloetta's)
class BloodWanderer
  attr_reader :state, :species

  # charsets: tried in order (Graphics/Characters/...); gate: who sees it (a
  # proc, e.g. a switch; nil: everyone)
  def initialize(net, species, default_name, moves, speed, charsets, battle_class, gate = nil)
    @net, @species, @default_name, @moves, @speed = net, species, default_name, moves, speed
    @charsets, @battle_class, @gate = charsets, battle_class, gate
    @state = nil
    @char = @sprite = nil
    @battle_triggered = false
    NetworkClient.on("#{net}_state") { |d| set_state(d) }
    NetworkClient.on("#{net}_cleared") { |_d| clear }
  end

  def name; GameData::Species.exists?(@species) ? GameData::Species.get(@species).name : @default_name; end
  def active?; !@state.nil? && (@gate.nil? || @gate.call ? true : false); end
  def here?(map_id = $game_map&.map_id); active? && !map_id.nil? && @state[:map_id] == map_id; end

  def set_state(d)
    return clear unless d["active"]
    @state = { map_id: d["map_id"].to_i, path: d["path"].map { |p| p.map(&:to_i) },
               ms_per_tile: [d["ms_per_tile"].to_i, 1].max, exit_dir: d["exit_dir"].to_i,
               hp: d["hp"].to_i, max_hp: d["max_hp"].to_i,
               started: System.unscaled_uptime - (d["elapsed_ms"].to_i / 1000.0) }
    destroy_sprite unless @char && @char.moving? && @char.map.map_id != @state[:map_id]
  end

  def clear
    @state = nil
    destroy_sprite
  end

  def destroy_sprite
    @sprite&.dispose
    @sprite = nil
    @char = nil
  end

  def position(ahead = false)
    ms = ((System.unscaled_uptime - @state[:started]) * 1000).to_i
    ms += @state[:ms_per_tile] if ahead
    ShadowLugia.position_at(@state[:path], @state[:ms_per_tile], ms, @state[:exit_dir])
  end

  def host_map
    id = @state[:map_id]
    return $game_map if $game_map&.map_id == id
    return $map_factory.getMapNoAdd(id) if $map_factory&.hasMap?(id)
    nil
  end

  def tick
    return destroy_sprite unless active? && BloodMewtwo.online? && $scene.is_a?(Scene_Map)
    map = host_map
    if @char && @char.map != map && @char.moving? && !@sprite.disposed?
      @char.update
      @sprite.update
      return
    end
    return destroy_sprite unless map
    if !@char || @char.map != map || @sprite.disposed?
      destroy_sprite
      vp = Spriteset_Map.viewport
      return unless vp
      charset = @charsets.find { |c| pbResolveBitmap("Graphics/Characters/#{c}") } || "Followers/000"
      @char = ShadowLugiaCharacter.new(map, @species, charset)
      @char.move_speed = @speed
      @char.moveto(*position[0, 2])
      @sprite = Sprite_Character.new(vp, @char)
    end
    @char.fly_to(*position(true)) unless @char.moving?
    @char.update
    @sprite.update
    check_trigger
  end

  # standing on the same tile starts the battle (once per meeting)
  def check_trigger
    return unless @char && @char.map == $game_map
    here = $game_player.x == @char.x && $game_player.y == @char.y
    if !here
      @battle_triggered = false
    elsif !@battle_triggered && !$game_system.map_interpreter.running? && !$game_temp.in_menu &&
          !$game_temp.message_window_showing
      @battle_triggered = true
      battle = pbBloodBossBattle(@net, @species, @moves, @battle_class, name)
      clear if battle && (battle.boss_caught || battle.boss_defeated)
    end
  end
end

#===============================================================================
# The battles: Blood Mewtwo's (001_BloodMewtwo.rb), with their own weakness
#===============================================================================
class Battle::BloodRotomEncounter < Battle::BloodMewtwoEncounter
  def net; "blood_rotom"; end
  def weaknesses; [:electric_move]; end
  def defeat_text(by); _INTL("{1} overloaded {2}!", by, @boss_name); end
  def elsewhere_text; _INTL("Lightning has struck {1} elsewhere too!", @boss_name); end
end

class Battle::BloodHoOhEncounter < Battle::BloodMewtwoEncounter
  def net; "blood_hooh"; end
  def weaknesses; [:dark_move]; end
  def defeat_text(by); _INTL("{1} smothered {2}'s flames!", by, @boss_name); end
  def elsewhere_text; _INTL("Darkness has wounded {1} elsewhere too!", @boss_name); end
end

BloodRotom = BloodWanderer.new("blood_rotom", BLOOD_ROTOM_SPECIES, "Blood Rotom", BLOOD_ROTOM_MOVES,
                               BLOOD_ROTOM_MOVE_SPEED, ["Followers/BLOODROTOM", "Followers/ROTOM"],
                               Battle::BloodRotomEncounter)
BloodHoOh  = BloodWanderer.new("blood_hooh", BLOOD_HOOH_SPECIES, "Blood Ho-Oh", BLOOD_HOOH_MOVES,
                               BLOOD_HOOH_MOVE_SPEED, ["Followers/BLOODHOOH", "Followers/HOOH"],
                               Battle::BloodHoOhEncounter)

EventHandlers.add(:on_enter_map, :blood_wanderers, proc { |_old_map_id|
  BloodRotom.destroy_sprite
  BloodHoOh.destroy_sprite
})
EventHandlers.add(:on_frame_update, :blood_wanderers, proc {
  BloodRotom.tick
  BloodHoOh.tick
})
