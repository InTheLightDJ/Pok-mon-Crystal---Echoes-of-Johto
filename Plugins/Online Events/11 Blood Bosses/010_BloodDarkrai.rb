#===============================================================================
# Blood Darkrai (server: handlers/blood_darkrai.js)
#
# Only a mod or an admin brings him (chat: Rai.Username; the chat shows
# "GO DARKRAI"). He hunts that player, but Blood Cresselia comes first: on the
# same map the two fight (HP bars over both), like Blood Lugia and Blood Suicune.
# He and his darkness exist only for players with BLOOD_SEE_BADGES badges.
#
# Darkness: it follows the player he's hunting (only they see it), on whatever
# map they're on. It grows only while he's on their map; fully dark, only a
# small circle round them can be seen until they use Flash (it works anywhere
# while they're in his darkness, and lasts as long as it does). A new target
# (or none) and it's gone. He can be seen even in the dark.
#
# On his target's map he roams freely, keeping well away from them, and now
# and then swoops past a few tiles off; he never comes closer until it's
# fully dark. Then he strikes: if he reaches you, you vanish
# and your camera follows him as he carries you off (as Blood Cresselia does),
# and you wake up in the New Dimension.
#
# Fly into him for a battle: only Dream Eater while he's asleep, and Flash (any
# time; it never stops working on him), hurt him (each a tenth of his HP; the
# last one strikes him down); only a Blood Ball can hold him.
#===============================================================================
BLOOD_DARKRAI_SPECIES = :BLOODDARKRAI
BLOOD_DARKRAI_MOVES   = [:DARKPULSE, :DARKVOID, :DREAMEATER, :SLUDGEBOMB]
BLOOD_DARKRAI_CHARSET = "Followers/BLOODDARKRAI"
BLOOD_DARKRAI_Z       = 100_000      # over the darkness (DarknessSprite: 99,998)
BLOOD_DARKNESS_Z      = 99_990
BLOOD_DARKNESS_OPEN   = 360          # light circle radius (px) with no darkness yet
BLOOD_DARKNESS_DARK   = 44           # fully dark (smaller than DarknessSprite#radiusMin, 64)
BLOOD_DARKNESS_FLASH  = 176          # fully dark, Flash used (DarknessSprite#radiusMax)

#===============================================================================
# The darkness over a map: black with a soft circle of light round the player
#===============================================================================
class BloodDarknessOverlay
  def initialize(viewport)
    @w = Graphics.width
    @h = Graphics.height
    @sprite = Sprite.new(viewport)
    @sprite.bitmap = Bitmap.new(@w * 2, @h * 2)
    @sprite.z = BLOOD_DARKNESS_Z
    @radius = nil
  end

  def disposed?; @sprite.disposed?; end

  def dispose
    @sprite.bitmap&.dispose
    @sprite.dispose
  end

  # level 0..1, flash: Flash is lighting this map
  def update(level, flash)
    if level <= 0.001
      @sprite.visible = false
      return
    end
    full = level >= 0.999
    r = if full then (flash ? BLOOD_DARKNESS_FLASH : BLOOD_DARKNESS_DARK)
        else BLOOD_DARKNESS_OPEN - ((BLOOD_DARKNESS_OPEN - BLOOD_DARKNESS_DARK * 1.5) * level)
        end
    r = [r, BLOOD_DARKNESS_FLASH].max if flash
    redraw(r.round) if @radius.nil? || (r.round - @radius).abs >= 6 || (full && r.round != @radius)
    @sprite.visible = true
    @sprite.opacity = full ? 255 : (90 + (150 * level)).clamp(0, 255)
    # the circle stays on the player
    px = $game_player.screen_x
    py = $game_player.screen_y - 16
    @sprite.x = px - @w
    @sprite.y = py - @h
  end

  # (as DarknessSprite#refresh, on a bitmap twice the screen so it can follow the player)
  def redraw(radius)
    @radius = radius
    b = @sprite.bitmap
    b.fill_rect(0, 0, b.width, b.height, Color.black)
    cx = @w
    cy = @h
    cradius = radius
    numfades = 5
    (1..numfades).each do |i|
      (cx - cradius..cx + cradius).each do |j|
        diff2 = (cradius * cradius) - ((j - cx) * (j - cx))
        next if diff2 < 0
        diff = Math.sqrt(diff2)
        b.fill_rect(j, cy - diff, 1, diff * 2, Color.new(0, 0, 0, 255.0 * (numfades - i) / numfades))
      end
      cradius = (cradius * 0.9).floor
    end
  end
end

module BloodDarkrai
  @state  = nil     # { map_id:, path:, ms_per_tile:, exit_dir:, mode:, face:, target:, carrying:, hp:, max_hp:, dueling:, started: }
  @char   = nil
  @sprite = nil
  @bars   = {}      # :darkrai / :cresselia => BloodBossHpBar
  @battle_triggered = false
  @watch  = nil     # being carried: { menu_disabled:, follower: }
  @caught = false
  @drop   = nil     # [map, x, y, dimension]
  @dropped_to = nil
  @played_anim = nil
  @gloom  = nil     # the darkness on me (his target): [level, rate per second, received at]
  @overlay = nil
  @flash_on = false # Flash used in his darkness (until it's gone)
  @hello_online = false

  class << self
    attr_reader :state, :char, :sprite

    def name
      GameData::Species.exists?(BLOOD_DARKRAI_SPECIES) ? GameData::Species.get(BLOOD_DARKRAI_SPECIES).name : "Blood Darkrai"
    end

    def online?; defined?(NetworkAuth) && NetworkAuth.logged_in?; end
    def active?; !@state.nil?; end
    def me?(name); online? && name.to_s.downcase == NetworkAuth.username.to_s.downcase; end
    def watching?; !@watch.nil?; end
    # (and to a player he was sent after by name, whatever their badges)
    def visible_to_me?; !!$player && ($player.badge_count >= BLOOD_SEE_BADGES || (@state && me?(@state[:target]))); end

    def set_state(d)
      unless d["active"]
        clear
        return
      end
      @state = { map_id: d["map_id"].to_i, path: d["path"].map { |p| p.map(&:to_i) },
                 ms_per_tile: [d["ms_per_tile"].to_i, 1].max, exit_dir: d["exit_dir"].to_i,
                 mode: d["mode"].to_s, face: d["face"].to_i, target: d["target"], carrying: d["carrying"],
                 hp: d["hp"].to_i, max_hp: [d["max_hp"].to_i, 1].max, dueling: d["dueling"] == true,
                 started: System.unscaled_uptime - (d["elapsed_ms"].to_i / 1000.0) }
      destroy_sprite unless @char && @char.moving? && @char.map.map_id != @state[:map_id]
    end

    def clear
      @state = nil
      destroy_sprite
    end

    def elapsed_ms; ((System.unscaled_uptime - @state[:started]) * 1000).to_i; end

    def position(ahead = false)
      ms = elapsed_ms
      ms += @state[:ms_per_tile] if ahead
      ShadowLugia.position_at(@state[:path], @state[:ms_per_tile], ms, @state[:exit_dir])
    end

    def host_map
      id = @state[:map_id]
      return $game_map if $game_map&.map_id == id
      return $map_factory.getMapNoAdd(id) if $map_factory&.hasMap?(id)
      nil
    end

    def entered_map
      destroy_sprite
      dispose_overlay
    end

    def destroy_sprite
      @sprite&.dispose
      @sprite = nil
      @char = nil
      dispose_bars
    end

    def dispose_bars
      @bars.each_value { |b| b.dispose unless b.disposed? }
      @bars.clear
    end

    def dispose_overlay
      @overlay.dispose if @overlay && !@overlay.disposed?
      @overlay = nil
    end

    def free?
      $scene.is_a?(Scene_Map) && !$game_system.map_interpreter.running? && !$game_temp.in_menu &&
        !$game_temp.message_window_showing && !$game_temp.player_transferring && !$game_temp.in_battle
    end

    #---------------------------------------------------------------------------
    # Darkness
    #---------------------------------------------------------------------------
    # the server's word on the darkness: whose it is, how dark, how fast it grows
    def set_dark(d)
      if d["target"] && me?(d["target"]) && d["level"].to_f + d["rate"].to_f > 0
        @gloom = [d["level"].to_f, d["rate"].to_f, System.unscaled_uptime]
      else
        @gloom = nil
        @flash_on = false
      end
    end

    def level
      return 0.0 unless @gloom
      (@gloom[0] + (@gloom[1] * (System.unscaled_uptime - @gloom[2]))).clamp(0.0, 1.0)
    end

    # I'm fully in his darkness (on a map that isn't naturally dark)
    def dark_here?
      $game_map && !$game_map.metadata&.dark_map && visible_to_me? && level >= 0.999
    end

    def flash_here?
      @flash_on || ($PokemonGlobal && $PokemonGlobal.flashUsed)
    end

    def flash!; @flash_on = true; end

    # his darkness is on me (any of it) but he isn't on this map: Flash chases it away
    def flash_clears?
      return false unless $game_map && online? && visible_to_me? && level > 0.001
      !(@state && @state[:map_id] == $game_map.map_id)
    end

    def clear_with_flash!
      @gloom = nil
      @flash_on = false
      @overlay&.update(0, false)
      NetworkClient.send_msg({ action: "blood_darkrai_flash", map_id: $game_map.map_id })
    end

    def update_darkness
      lv = visible_to_me? && online? ? level : 0.0
      if lv <= 0.001
        @overlay&.update(0, false)
        return
      end
      vp = Spriteset_Map.viewport
      return unless vp
      @overlay = nil if @overlay&.disposed?
      @overlay ||= BloodDarknessOverlay.new(vp)
      @overlay.update(lv, flash_here?)
    end

    #---------------------------------------------------------------------------
    # Every frame
    #---------------------------------------------------------------------------
    def tick
      # on every (re)login: where he is and the darkness
      now_online = online? && $player
      NetworkClient.send_msg({ action: "blood_darkrai_hello" }) if now_online && !@hello_online
      @hello_online = now_online
      start_watch if @caught && free?
      do_drop if @drop && $scene.is_a?(Scene_Map) && !$game_temp.player_transferring && !$game_temp.in_battle
      after_drop if @dropped_to
      watch_tick
      update_darkness if $scene.is_a?(Scene_Map)
      unless active? && online? && $scene.is_a?(Scene_Map) && visible_to_me?
        destroy_sprite
        return
      end
      map = host_map
      if @char && @char.map != map && @char.moving? && !@sprite.disposed?
        @char.update
        @sprite.update
        @sprite.z = BLOOD_DARKRAI_Z
        follow_camera
        return
      end
      return destroy_sprite unless map
      if !@char || @char.map != map || @sprite.disposed?
        destroy_sprite
        vp = Spriteset_Map.viewport
        return unless vp
        charset = pbResolveBitmap("Graphics/Characters/#{BLOOD_DARKRAI_CHARSET}") ? BLOOD_DARKRAI_CHARSET : "Followers/000"
        @char = ShadowLugiaCharacter.new(map, BLOOD_DARKRAI_SPECIES, charset)
        @char.moveto(*position[0, 2])
        @sprite = Sprite_Character.new(vp, @char)
      end
      @char.move_speed = BLOOD_BOSS_SPEEDS[@state[:ms_per_tile]] || 3
      unless @char.moving?
        @char.fly_to(*position(true))
        @char.instance_variable_set(:@direction, @state[:face]) if @state[:face] > 0 && !@char.moving?
      end
      play_deliver_anim
      @char.update
      @sprite.update
      @sprite.z = BLOOD_DARKRAI_Z     # seen even in the dark
      update_bars
      follow_camera
      check_trigger
    end

    def play_deliver_anim
      return unless @state[:mode] == "deliver" && !@played_anim.equal?(@state) && @char.map == $game_map
      @played_anim = @state
      @char.animation_id = (GhostTrainer.teleport_anim_id rescue 16)
      pbSEPlay("Teleport") if FileTest.audio_exist?("Audio/SE/Teleport")
    end

    #---------------------------------------------------------------------------
    # The duel with Blood Cresselia: HP bars over both, a flash on each blow
    #---------------------------------------------------------------------------
    def update_bars
      c = defined?(BloodCresselia) ? BloodCresselia : nil
      together = @char.map == $game_map && (@state[:dueling] ||
                 (c&.state && c.char && c.char.map == $game_map))
      return dispose_bars unless together
      vp = Spriteset_Map.viewport
      return unless vp
      @bars[:darkrai] ||= BloodBossHpBar.new(vp)
      @bars[:darkrai].update(@sprite, @char, @state[:hp].to_f / @state[:max_hp])
      if c&.state && c.char && c.sprite && !c.sprite.disposed? && c.char.map == $game_map
        @bars[:cresselia] ||= BloodBossHpBar.new(vp)
        @bars[:cresselia].update(c.sprite, c.char, c.state[:hp].to_f / [c.state[:max_hp], 1].max)
      elsif @bars[:cresselia]
        @bars.delete(:cresselia).dispose
      end
    end

    def duel_hit(d)
      return unless $game_map && d["map_id"].to_i == $game_map.map_id && visible_to_me?
      @state[:hp] = d["darkrai_hp"].to_i if @state
      if defined?(BloodCresselia) && BloodCresselia.state
        BloodCresselia.state[:hp] = d["cres_hp"].to_i
        BloodCresselia.state[:max_hp] = d["cres_max"].to_i
      end
      target = d["by"] == "cresselia" ? @sprite : (defined?(BloodCresselia) ? BloodCresselia.sprite : nil)
      target.flash(Color.new(255, 40, 40, 220), 12) if target && !target.disposed?
      pbSEPlay(BLOOD_DUEL_HIT_SE, 60) if FileTest.audio_exist?("Audio/SE/#{BLOOD_DUEL_HIT_SE}")
    end

    #---------------------------------------------------------------------------
    # Flying into him: the battle (not while he's carrying you)
    #---------------------------------------------------------------------------
    def check_trigger
      return if watching? || @caught || !@char || @char.map != $game_map
      here = $game_player.x == @char.x && $game_player.y == @char.y
      if !here
        @battle_triggered = false
      elsif !@battle_triggered && !$game_system.map_interpreter.running? && !$game_temp.in_menu &&
            !$game_temp.message_window_showing
        @battle_triggered = true
        battle = pbBloodBossBattle("blood_darkrai", BLOOD_DARKRAI_SPECIES, BLOOD_DARKRAI_MOVES,
                                   Battle::BloodDarkraiEncounter, name)
        clear if battle && (battle.boss_caught || battle.boss_defeated)
      end
    end

    #---------------------------------------------------------------------------
    # Taken: hidden, can't move, the camera follows him
    #---------------------------------------------------------------------------
    def captured(d)
      return unless me?(d["username"])
      @caught = true
      $game_screen.start_flash(Color.new(0, 0, 0, 255), 20) if $game_screen
      pbSEPlay("Battle recall") if FileTest.audio_exist?("Audio/SE/Battle recall")
    end

    def start_watch
      @caught = false
      return if watching?
      follower = defined?(FollowingPkmn) && $PokemonGlobal.follower_toggled
      @watch = { menu_disabled: $game_system.menu_disabled, follower: follower }
      FollowingPkmn.toggle_off(false) if follower
      $game_player.transparent = true
      $game_system.menu_disabled = true
      pbMessage(_INTL("The darkness closed around you...\n{1} is carrying you away...", name))
    end

    def transfer(map_id, x, y, dir = 2)
      $game_temp.player_new_map_id    = map_id
      $game_temp.player_new_x         = x
      $game_temp.player_new_y         = y
      $game_temp.player_new_direction = dir
      $game_temp.player_transferring  = true
    end

    def watch_tick
      return unless watching?
      return if $game_temp.player_transferring || !$scene.is_a?(Scene_Map)
      unless @state && me?(@state[:carrying])
        # he isn't carrying me any more and no drop came (the connection dropped
        # on the way, or he's gone) for 3 seconds: off to the New Dimension anyway
        @watch[:lost] ||= System.unscaled_uptime
        @drop ||= [508, 14, 4, true] if System.unscaled_uptime - @watch[:lost] > 3
        return
      end
      @watch[:lost] = nil
      if $game_map.map_id != @state[:map_id] && !(@char && @char.moving? && @char.map == $game_map)
        transfer(@state[:map_id], *position[0, 2])
      end
    end

    def follow_camera
      return unless watching? && @char && @char.map == $game_map
      $game_map.display_x = @char.real_x - Game_Player::SCREEN_CENTER_X
      $game_map.display_y = @char.real_y - Game_Player::SCREEN_CENTER_Y
    end

    def drop(d); @drop = [d["map_id"].to_i, d["x"].to_i, d["y"].to_i, d["dimension"] == true]; end

    def do_drop
      map_id, x, y, dimension = @drop
      @drop = nil
      @caught = false
      w = @watch
      @watch = nil
      $game_player.transparent = false
      if w
        $game_system.menu_disabled = w[:menu_disabled]
        FollowingPkmn.toggle_on(false) if w[:follower]
      end
      transfer(map_id, x, y)
      @dropped_to = [map_id, dimension]
    end

    def after_drop
      map_id, dimension = @dropped_to
      return unless $game_map&.map_id == map_id && free?
      @dropped_to = nil
      if dimension
        pbMessage(_INTL("You woke up somewhere else entirely... {1} left you in another dimension.", name))
      else
        pbMessage(_INTL("{1} is gone! You're free!", name))
      end
    end
  end
end

#===============================================================================
# The battle: only Dream Eater while he's asleep, and Flash, hurt him; Blood Balls only
#===============================================================================
class Battle::BloodDarkraiEncounter < Battle::BloodMewtwoEncounter
  # Flash landed on him: a tenth of his HP
  def flash_hurt(boss)
    return if !boss || boss.fainted?
    old = blood_weak_window
    self.blood_weak_window = :effect
    begin
      boss.pbReduceHP(weakness_chunk(boss))
    ensure
      self.blood_weak_window = old
    end
    pbDisplay(_INTL("The light burned {1}!", boss.pbThis(true)))
    boss.pbFaint if boss.fainted?
  end

  def net; "blood_darkrai"; end
  def weaknesses; []; end
  def weak_move?(move, user)
    boss = @battlers[1]
    move.id == :DREAMEATER && boss && boss.asleep?
  end
  def wounds_text(boss); _INTL("{1}'s wounds close instantly!", boss.pbThis); end
  def defeat_text(by); _INTL("{1} struck {2} down!", by, @boss_name); end
  def elsewhere_text; _INTL("{1} has been wounded elsewhere!", @boss_name); end
end

# Flash on him (LowerTargetAccuracy1, which Sand Attack and Smokescreen share:
# only Flash counts): never fails (even with his accuracy at its lowest), and
# burns him
class Battle::Move::LowerTargetAccuracy1
  def blood_darkrai_flash?(target)
    @id == :FLASH && @battle.is_a?(Battle::BloodDarkraiEncounter) && @battle.boss_battler?(target)
  end

  def pbFailsAgainstTarget?(user, target, show_message)
    return false if blood_darkrai_flash?(target)
    super
  end

  def pbEffectAgainstTarget(user, target)
    ret = super
    @battle.flash_hurt(target) if blood_darkrai_flash?(target) && user != target
    ret
  end
end

# Dream Eater is Psychic and he's Dark (immune), so on him, asleep, it lands
# as a normal hit instead of "It doesn't affect..." (the weakness hit then
# takes its tenth of his HP as usual). Awake it still fails ("wasn't affected").
class Battle::Move::HealUserByHalfOfDamageDoneIfTargetAsleep
  def pbCalcTypeMod(moveType, user, target)
    ret = super
    if @battle.is_a?(Battle::BloodDarkraiEncounter) && @battle.boss_battler?(target) &&
       target.asleep? && Effectiveness.ineffective?(ret)
      ret = Effectiveness::NORMAL_EFFECTIVE_MULTIPLIER
    end
    ret
  end
end

#===============================================================================
# While he's carrying you, you don't walk or talk to anything
#===============================================================================
module BloodDarkraiCarriedPlayer
  def update_command_new
    return if BloodDarkrai.watching?
    super
  end

  def update_event_triggering
    if BloodDarkrai.watching?
      $game_temp.interact_calling = false
      return
    end
    super
  end
end
Game_Player.prepend(BloodDarkraiCarriedPlayer)

#===============================================================================
# Flash works on a map he's made fully dark (not just on naturally dark maps)
#===============================================================================
_blood_darkrai_can_flash = HiddenMoveHandlers::CanUseMove[:FLASH]
_blood_darkrai_use_flash = HiddenMoveHandlers::UseMove[:FLASH]

HiddenMoveHandlers::CanUseMove.add(:FLASH, proc { |move, pkmn, showmsg|
  # away from him: Flash chases his darkness off for good
  if BloodDarkrai.flash_clears?
    next pbCheckHiddenMoveBadge(Settings::BADGE_FOR_FLASH, showmsg)
  end
  if BloodDarkrai.dark_here?
    next false if !pbCheckHiddenMoveBadge(Settings::BADGE_FOR_FLASH, showmsg)
    if BloodDarkrai.flash_here?
      pbMessage(_INTL("Flash is already being used.")) if showmsg
      next false
    end
    next true
  end
  next _blood_darkrai_can_flash ? _blood_darkrai_can_flash.call(move, pkmn, showmsg) : false
})

HiddenMoveHandlers::UseMove.add(:FLASH, proc { |move, pokemon|
  if BloodDarkrai.flash_clears?
    if !pbHiddenMoveAnimation(pokemon)
      pbMessage(_INTL("{1} used {2}!", pokemon.name, GameData::Move.get(move).name))
    end
    BloodDarkrai.clear_with_flash!
    pbMessage(_INTL("The light chased {1}'s darkness away!", BloodDarkrai.name))
    next true
  end
  if BloodDarkrai.dark_here?
    next false if BloodDarkrai.flash_here?
    if !pbHiddenMoveAnimation(pokemon)
      pbMessage(_INTL("{1} used {2}!", pokemon.name, GameData::Move.get(move).name))
    end
    BloodDarkrai.flash!
    next true
  end
  next _blood_darkrai_use_flash ? _blood_darkrai_use_flash.call(move, pokemon) : false
})

#===============================================================================
# Server messages and hooks
#===============================================================================
NetworkClient.on("blood_darkrai_state") { |d| BloodDarkrai.set_state(d) }
NetworkClient.on("blood_darkrai_dark") { |d| BloodDarkrai.set_dark(d) }
NetworkClient.on("blood_darkrai_cleared") { |_d| BloodDarkrai.clear }
NetworkClient.on("blood_darkrai_captured") { |d| BloodDarkrai.captured(d) }
NetworkClient.on("blood_darkrai_drop") { |d| BloodDarkrai.drop(d) }
NetworkClient.on("blood_darkrai_duel_hit") { |d| BloodDarkrai.duel_hit(d) }

EventHandlers.add(:on_enter_map, :blood_darkrai, proc { |_old_map_id| BloodDarkrai.entered_map })
EventHandlers.add(:on_frame_update, :blood_darkrai, proc { BloodDarkrai.tick })
