#===============================================================================
# Ghost Town (map 510) and the Ultra Beasts that sleep under it
# (server: handlers/ghost_town.js, handlers/ultra_beasts.js)
#
# The gate: rows of trees on Route 30 and Route 32 (events named "GhostGate").
# The server says when they're down (ghost_town_state: Blood Mewtwo / Blood
# Celebi broke one, Blood Groudon / Kyogre went in, an Ultra Beast burst out);
# then they're gone from every game until it says they're back. Except for a
# player with fewer than GHOST_TOWN_BADGES badges: for them the trees never
# fall, whatever breaks them (Game_Event#erase is blocked for GhostGate events).
#
# The ghosts: Ghost Town's people are events named "GhostTown(guy)" and
# "GhostTown(girl)" in the Ghost Guy's and Ghost Girl's colors (set on the map:
# _tools/ghost_town/build.rb).
#
# Waking them: a battle in Ghost Town that lasts long enough (the server
# decides: ghost_town_battle), or Groudon and Kyogre fighting there. Every
# player online then stops: the screen shakes, a "!" pops over them, and they
# hear about it (ultra_wake).
#
# The beasts fly over the routes and towns fighting each other: each blow
# shakes the screen of everyone on that map and breaks the events round the
# one hit. Each has an HP bar over it. Step onto one: a battle. Everything
# hurts it, but no more than ULTRA_TURN_CAP of its shared HP a turn; it comes
# in a few levels above your best (ULTRA_LEVEL_BONUS) brimming with power
# (ULTRA_BOOSTS), and gives ULTRA_EXP_MULT times the EXP. Only a Beast Ball
# catches one (the first catch the server hears of wins).
#===============================================================================
GHOST_TOWN_MAP     = 510
GHOST_TOWN_BADGES  = 8         # the gate trees never fall for a player with fewer badges than this
ULTRA_TURN_CAP     = 600       # must match TURN_CAP (ultra_beasts.js)
ULTRA_KILLERS      = [:TYPENULL, :SILVALLY]   # beast killers: the cap is doubled with one out
ULTRA_KILLER_MULT  = 2         # must match KILLER_MULT (ultra_beasts.js)
ULTRA_LEVEL_BONUS  = 5
ULTRA_EXP_MULT     = 3
ULTRA_BALL         = :BEASTBALL
ULTRA_SHAKE        = [6, 8, 14]        # power, speed, frames: a blow on your map
ULTRA_WAKE_SHAKE   = [9, 9, 160]       # the ground waking
ULTRA_HIT_SE       = "Anim/Earth1"
ULTRA_BREAK_TIME   = 0.5
ULTRA_MOVES = {
  NIHILEGO:    [:POWERGEM, :SLUDGEBOMB, :DAZZLINGGLEAM, :TOXIC],
  BUZZWOLE:    [:LEECHLIFE, :DRAINPUNCH, :ICEPUNCH, :BULKUP],
  PHEROMOSA:   [:HIGHJUMPKICK, :LUNGE, :ICEBEAM, :QUIVERDANCE],
  XURKITREE:   [:THUNDERBOLT, :ENERGYBALL, :DAZZLINGGLEAM, :TAILGLOW],
  CELESTEELA:  [:HEAVYSLAM, :FLAMETHROWER, :AIRSLASH, :LEECHSEED],
  KARTANA:     [:LEAFBLADE, :SMARTSTRIKE, :SACREDSWORD, :SWORDSDANCE],
  GUZZLORD:    [:CRUNCH, :DRAGONPULSE, :HEAVYSLAM, :BELCH],
  NAGANADEL:   [:DRAGONPULSE, :SLUDGEWAVE, :FIREBLAST, :NASTYPLOT],
  STAKATAKA:   [:GYROBALL, :STONEEDGE, :SUPERPOWER, :TRICKROOM],
  BLACEPHALON: [:MINDBLOWN, :SHADOWBALL, :FIREBLAST, :CALMMIND],
}
# raised as the battle starts: [stat, stages]
ULTRA_BOOSTS = {
  NIHILEGO:    [[:SPECIAL_DEFENSE, 2]],
  BUZZWOLE:    [[:ATTACK, 2]],
  PHEROMOSA:   [[:SPEED, 2]],
  XURKITREE:   [[:SPECIAL_ATTACK, 2]],
  CELESTEELA:  [[:DEFENSE, 1], [:SPECIAL_DEFENSE, 1]],
  KARTANA:     [[:ATTACK, 2]],
  GUZZLORD:    [[:DEFENSE, 1], [:SPECIAL_DEFENSE, 1]],
  NAGANADEL:   [[:SPECIAL_ATTACK, 1], [:SPEED, 1]],
  STAKATAKA:   [[:DEFENSE, 2]],
  BLACEPHALON: [[:SPECIAL_ATTACK, 2]],
}

module GhostTown
  @open = false
  @by = nil
  @battle_t0 = nil

  class << self
    attr_reader :open, :by

    def set_state(d)
      was = @open
      @open = d["open"] == true
      @by = d["by"]
      close_gate if was && !@open
    end

    # shut again (the ghosts regrew them, or the titans are gone): the trees come back now
    def close_gate
      loaded_maps.each do |map|
        map.events.each_value do |ev|
          next unless ev.name.to_s.start_with?("GhostGate") && ev.instance_variable_get(:@erased)
          ev.instance_variable_set(:@erased, false)
          ev.refresh
        end
      end
    rescue StandardError
      nil
    end

    def online?; BloodMewtwo.online?; end
    def logged_in; NetworkClient.send_msg({ action: "ghost_town_hello" }); end

    def loaded_maps
      maps = $map_factory ? $map_factory.maps.compact : []
      maps << $game_map if $game_map && !maps.include?($game_map)
      maps
    end

    def tick
      return unless $scene.is_a?(Scene_Map) && $game_map
      open_gate if @open
    end

    # the gate trees: gone while it's open
    def open_gate
      return if sealed?          # (under GHOST_TOWN_BADGES badges they never fall)
      loaded_maps.each do |map|
        map.events.each_value do |ev|
          next unless ev.name.to_s.start_with?("GhostGate")
          ev.erase unless ev.instance_variable_get(:@erased)
        end
      end
    end

    # a battle here: the server hears how long it lasted
    def battle_started; @battle_t0 = [System.uptime, $game_map&.map_id]; end
    def battle_ended
      t0, map = @battle_t0
      @battle_t0 = nil
      return unless t0 && map == GHOST_TOWN_MAP && online?
      NetworkClient.send_msg({ action: "ghost_town_battle", map_id: map, seconds: (System.uptime - t0).round })
    end
  end
end

class Battle
  alias _ghost_town_pbStartBattle pbStartBattle unless method_defined?(:_ghost_town_pbStartBattle)
  def pbStartBattle
    GhostTown.battle_started
    _ghost_town_pbStartBattle
  ensure
    GhostTown.battle_ended
  end
end

# Under GHOST_TOWN_BADGES badges the gate trees stay put, whatever breaks them
# (the open gate, Blood Mewtwo / Celebi, the beasts' blows): nothing can erase them
module GhostTown
  def self.sealed?
    $player && $player.badge_count < GHOST_TOWN_BADGES
  rescue StandardError
    false
  end
end

class Game_Event
  alias _ghost_town_erase erase unless method_defined?(:_ghost_town_erase)
  def erase
    if name.to_s.start_with?("GhostGate") && GhostTown.sealed?
      @opacity = 255
      return
    end
    _ghost_town_erase
  end
end

#===============================================================================
# The beasts on the map
#===============================================================================
module UltraBeasts
  @beasts  = {}      # id => { species:, name:, map_id:, path:, ms_per_tile:, exit_dir:, started:, hp:, max_hp: }
  @broken  = {}      # map id => [event ids]
  @sprites = {}      # id => { char:, sprite:, bar:, drawn: }
  @fading  = {}      # [map id, event id] => uptime
  @wake    = nil     # { names:, at: } the alert waiting to be shown
  @triggered = nil   # the beast whose tile we're standing on (once per meeting)

  class << self
    def online?; BloodMewtwo.online?; end
    def name(sp); GameData::Species.exists?(sp) ? GameData::Species.get(sp).name : sp.to_s.capitalize; end

    def set_state(d)
      unless d["active"]
        @beasts.clear
        @broken.clear
        destroy_all
        return
      end
      now = System.unscaled_uptime
      fresh = {}
      (d["beasts"] || []).each do |b|
        fresh[b["id"].to_i] = { species: b["species"].to_s.to_sym, name: b["name"].to_s, map_id: b["map_id"].to_i,
                                path: b["path"].map { |p| p.map(&:to_i) }, ms_per_tile: [b["ms_per_tile"].to_i, 1].max,
                                exit_dir: b["exit_dir"].to_i, started: now - (b["elapsed_ms"].to_i / 1000.0),
                                hp: b["hp"].to_i, max_hp: [b["max_hp"].to_i, 1].max }
      end
      (@beasts.keys - fresh.keys).each { |id| destroy(id) }
      @beasts = fresh
      @broken = {}
      (d["broken"] || {}).each { |k, v| @broken[k.to_i] = v.map(&:to_i) }
    end

    def gone(d); id = d["id"].to_i; @beasts.delete(id); destroy(id); end

    def position(b, ahead = false)
      ms = ((System.unscaled_uptime - b[:started]) * 1000).to_i
      ms += b[:ms_per_tile] if ahead
      ShadowLugia.position_at(b[:path], b[:ms_per_tile], ms, b[:exit_dir])
    end

    def speed_of(ms); ms <= 70 ? 5 : ms <= 140 ? 4 : ms <= 300 ? 3 : 2; end

    #---------------------------------------------------------------------------
    def destroy(id)
      s = @sprites.delete(id)
      return unless s
      s[:sprite]&.dispose
      s[:bar]&.bitmap&.dispose
      s[:bar]&.dispose
    end
    def destroy_all; @sprites.keys.each { |id| destroy(id) }; end

    def tick
      return destroy_all unless online? && $scene.is_a?(Scene_Map) && $game_map
      show_wake if @wake
      break_events
      vp = Spriteset_Map.viewport
      @beasts.each do |id, b|
        s = @sprites[id]
        if b[:map_id] != $game_map.map_id
          destroy(id) if s && !(s[:char].moving? && s[:char].map == $game_map)
          next
        end
        if !s || s[:char].map != $game_map || s[:sprite].disposed?
          destroy(id)
          next unless vp
          cs = "Followers/#{b[:species]}"
          cs = "Followers/000" unless pbResolveBitmap("Graphics/Characters/#{cs}")
          char = ShadowLugiaCharacter.new($game_map, b[:species], cs)
          char.move_speed = speed_of(b[:ms_per_tile])
          char.moveto(*position(b)[0, 2])
          s = @sprites[id] = { char: char, sprite: Sprite_Character.new(vp, char), bar: nil, drawn: nil }
        end
        s[:char].fly_to(*position(b, true)) unless s[:char].moving?
        s[:char].update
        s[:sprite].update
        draw_bar(s, b)
      end
      check_trigger
    end

    # its HP over its head
    def draw_bar(s, b)
      unless s[:bar]
        s[:bar] = Sprite.new(Spriteset_Map.viewport)
        s[:bar].bitmap = Bitmap.new(44, 8)
        s[:bar].z = 99_000
      end
      key = [b[:hp], b[:max_hp]]
      if s[:drawn] != key
        s[:drawn] = key
        bmp = s[:bar].bitmap
        bmp.clear
        bmp.fill_rect(0, 0, 44, 8, Color.new(20, 0, 40, 220))
        f = (40 * b[:hp].to_f / b[:max_hp]).round.clamp(0, 40)
        col = b[:hp] * 4 > b[:max_hp] ? Color.new(170, 70, 255) : Color.new(255, 60, 90)
        bmp.fill_rect(2, 2, f, 4, col)
      end
      spr = s[:sprite]
      h = spr.src_rect.height > 0 ? spr.src_rect.height : 64
      s[:bar].x = s[:char].screen_x - 22
      s[:bar].y = s[:char].screen_y - h - 4
      s[:bar].visible = spr.visible
    end

    #---------------------------------------------------------------------------
    # A blow: the screen shakes (on that map), its bar drops, events break
    def hit(d)
      b = @beasts[d["id"].to_i]
      b[:hp] = d["hp"].to_i if b
      m = d["map_id"].to_i
      (@broken[m] ||= []).concat(d["broke"].map(&:to_i)).uniq! if d["broke"].is_a?(Array)
      return unless $game_map&.map_id == m && $scene.is_a?(Scene_Map)
      $game_screen.start_shake(*ULTRA_SHAKE)
      pbSEPlay(ULTRA_HIT_SE, 70) if FileTest.audio_exist?("Audio/SE/#{ULTRA_HIT_SE}")
      s = @sprites[d["id"].to_i]
      s[:sprite].flash(Color.new(255, 255, 255, 200), 10) if s && !s[:sprite].disposed?
      now = System.unscaled_uptime
      d["broke"].to_a.each { |eid| @fading[[m, eid.to_i]] ||= now }
    end

    def break_events
      now = System.unscaled_uptime
      GhostTown.loaded_maps.each do |map|
        (@broken[map.map_id] || []).each do |eid|
          ev = map.events[eid]
          next if !ev || ev.instance_variable_get(:@erased) || BloodMewtwo.busy?(map, eid)
          if (t0 = @fading[[map.map_id, eid]])
            t = (now - t0) / ULTRA_BREAK_TIME
            if t >= 1
              ev.erase
              ev.opacity = 255
              @fading.delete([map.map_id, eid])
            else
              ev.opacity = (255 * (1 - t)).to_i
            end
          else
            ev.erase
          end
        end
      end
    end

    #---------------------------------------------------------------------------
    # The ground wakes: everyone stops
    def woke(d)
      @wake = { names: (d["names"] || []).map(&:to_s), at: System.unscaled_uptime }
    end

    def show_wake
      return @wake = nil if System.unscaled_uptime - @wake[:at] > 90
      return if $game_system.map_interpreter.running? || $game_temp.in_menu || $game_temp.message_window_showing ||
                $game_player.moving?
      w = @wake
      @wake = nil
      $game_player.straighten
      $game_screen.start_shake(*ULTRA_WAKE_SHAKE)
      pbSEPlay(ULTRA_HIT_SE) if FileTest.audio_exist?("Audio/SE/#{ULTRA_HIT_SE}")
      $game_player.animation_id = BloodMewtwo.exclaim_anim_id
      pbWait(1.2)
      if $game_map.map_id == GHOST_TOWN_MAP
        pbMessage(_INTL("The ground is splitting open under your feet!"))
      else
        pbMessage(_INTL("The ground is shaking...!"))
      end
      list = w[:names].join(", ")
      pbMessage(_INTL("Something that slept beneath Ghost Town for a thousand years has woken up!"))
      pbMessage(_INTL("{1}... they're loose!", list)) unless list.empty?
    end

    #---------------------------------------------------------------------------
    # Standing on one's tile: a battle
    def check_trigger
      here = @sprites.find { |_, s| s[:char].map == $game_map && s[:char].x == $game_player.x && s[:char].y == $game_player.y }
      unless here
        @triggered = nil
        return
      end
      id = here[0]
      return if @triggered == id || $game_system.map_interpreter.running? || $game_temp.in_menu || $game_temp.message_window_showing
      @triggered = id
      start_battle(id)
    end

    def start_battle(id)
      b = @beasts[id]
      return unless b
      battle = pbUltraBeastBattle(id, b[:species], name(b[:species]))
      gone({ "id" => id }) if battle && (battle.boss_caught || battle.boss_defeated)
    end
  end
end

#===============================================================================
# The battle (Battle::BloodMewtwoEncounter's shared HP, open damage like the
# blood gods, a Beast Ball to catch it)
#===============================================================================
def pbUltraBeastBattle(id, species, beast_name)
  unless $player.party.compact.any? { |p| p.hp > 0 && !p.egg? }
    pbMessage(_INTL("Your Pokémon are too tired to fight!\nHeal them at a Pokémon Center first."))
    return nil
  end
  return nil unless GameData::Species.exists?(species)
  result = nil
  cb = NetworkClient.on("ultra_engage") { |d| result = d }
  NetworkClient.send_msg({ action: "ultra_found", map_id: $game_map.map_id, id: id })
  300.times { Graphics.update; Input.update; NetworkClient.update; break if result }
  NetworkClient.remove("ultra_engage", cb)
  unless result
    pbMessage(_INTL("Couldn't reach the server. Try again in a moment."))
    return nil
  end
  unless result["active"]
    pbMessage(_INTL("{1} tore away before you could reach it!", beast_name))
    return nil
  end
  best = $player.party.compact.reject(&:egg?).map(&:level).max || 5
  level = (best + ULTRA_LEVEL_BONUS).clamp(5, GameData::GrowthRate.max_level)
  boss = Pokemon.new(species, level)
  boss.forget_all_moves
  (ULTRA_MOVES[species] || []).select { |m| GameData::Move.exists?(m) }.each { |m| boss.learn_move(m) }
  boss.item = nil
  boss.iv.each_key { |s| boss.iv[s] = Pokemon::IV_STAT_LIMIT }
  boss.instance_variable_set(:@ultra_exp, ULTRA_EXP_MULT)
  boss.calc_stats
  max_units = [result["max_hp"].to_i, 1].max
  boss.hp = [(result["hp"].to_f / max_units * boss.totalhp).round, 1].max

  player_trainers, ally_items, player_party, party_starts =
    BattleCreationHelperMethods.set_up_player_trainers([boss])
  scene  = BattleCreationHelperMethods.create_battle_scene
  battle = Battle::UltraBeastEncounter.new(scene, player_party, [boss], player_trainers, beast_name, max_units, id)
  battle.party1starts   = party_starts
  battle.party2starts   = [0]
  battle.ally_items     = ally_items
  battle.items          = []
  battle.internalBattle = true
  battle.expGain        = true
  battle.moneyGain      = false
  setBattleRule("single") if $game_temp.battle_rules["size"].nil?
  BattleCreationHelperMethods.prepare_battle(battle)
  $game_temp.clear_battle_rules
  bgm = (pbGetWildBattleBGM([boss]) rescue $data_system.battle_bgm)
  EventHandlers.trigger(:on_start_battle)
  outcome = Battle::Outcome::UNDECIDED
  pbBattleAnimation(bgm, 0, [boss]) do
    pbSceneStandby { outcome = battle.pbStartBattle }
    BattleCreationHelperMethods.after_battle(outcome, false)
  end
  battle.net_cleanup
  battle
end

class Battle::UltraBeastEncounter < Battle::BloodMewtwoEncounter
  # beast_id: which one (the server's ultra_cleared goes to everyone, for every beast)
  def initialize(scene, player_party, boss_party, player_trainers, boss_name, max_units, beast_id)
    super(scene, player_party, boss_party, player_trainers, boss_name, max_units)
    @beast_id = beast_id
    NetworkClient.remove("ultra_cleared", @_cl_cb)
    @_cl_cb = NetworkClient.on("ultra_cleared") do |d|
      if d["id"].to_i == @beast_id
        @cleared_ext   = d
        @sync_received = true
      end
    end
  end

  def net; "ultra"; end
  def weaknesses; []; end
  def open_damage?; true; end
  # Type: Null and Silvally were made to fight these: with one out on your
  # side, the battle can take ULTRA_KILLER_MULT times as much a turn
  def beast_killer_out?
    @battlers.any? { |b| b && b.index.even? && !b.fainted? && ULTRA_KILLERS.include?(b.species) }
  end
  def damage_cap; beast_killer_out? ? ULTRA_TURN_CAP * ULTRA_KILLER_MULT : ULTRA_TURN_CAP; end
  def damage_extra; beast_killer_out? ? { killer: true } : {}; end
  def catchable?; true; end
  def ball_block_text; _INTL("Only a Beast Ball can hold {1}!", @boss_name); end
  def wounds_text(boss); _INTL("{1} shrugs it off! It can't be hurt any more this turn!", boss.pbThis); end
  def defeat_text(by); _INTL("{1} brought {2} down!", by, @boss_name); end
  def elsewhere_text; _INTL("Other trainers are fighting {1} too!", @boss_name); end
  def meloetta_cure(_boss); end

  # only a Beast Ball (Battle's own throw, not the Blood Ball rule)
  def pbThrowPokeBall(idxBattler, ball, catch_rate = nil, showPlayer = false)
    if ball != ULTRA_BALL
      pbDisplay(_INTL("Only a Beast Ball can hold {1}!", @boss_name))
      return
    end
    Battle.instance_method(:pbThrowPokeBall).bind(self).call(idxBattler, ball, catch_rate, showPlayer)
  end

  # brimming with power as the battle starts
  def pbOnAllBattlersEnteringBattle
    super
    return if @ultra_boosted
    @ultra_boosted = true
    boss = @battlers[1]
    return unless boss && !boss.fainted?
    pbDisplay(_INTL("{1} is overflowing with a strange power from beyond!", boss.pbThis))
    (ULTRA_BOOSTS[boss.species] || []).each do |stat, n|
      boss.pbRaiseStatStage(stat, n, boss) if boss.pbCanRaiseStatStage?(stat, boss)
    end
  end
end

# a Beast Ball can be thrown at them (the Blood Ball rule blocks every other ball)
class << ItemHandlers
  alias _ultra_triggerCanUseInBattle triggerCanUseInBattle unless method_defined?(:_ultra_triggerCanUseInBattle)
  def triggerCanUseInBattle(item, pkmn, battler, move, firstAction, battle, scene, showMessages = true)
    if battle.is_a?(Battle::UltraBeastEncounter) && GameData::Item.exists?(item) && GameData::Item.get(item).is_poke_ball?
      unless item == ULTRA_BALL
        scene.pbDisplay(battle.ball_block_text) if showMessages
        return false
      end
      return _blood_mewtwo_triggerCanUseInBattle(item, pkmn, battler, move, firstAction, battle, scene, showMessages)
    end
    _ultra_triggerCanUseInBattle(item, pkmn, battler, move, firstAction, battle, scene, showMessages)
  end
end

# their EXP: ULTRA_EXP_MULT times
class Pokemon
  alias _ultra_base_exp base_exp unless method_defined?(:_ultra_base_exp)
  def base_exp
    m = @ultra_exp
    m ? _ultra_base_exp * m : _ultra_base_exp
  end
end

#===============================================================================
# Server messages and hooks
#===============================================================================
NetworkClient.on("ghost_town_state") { |d| GhostTown.set_state(d) }
NetworkClient.on("ultra_state")      { |d| UltraBeasts.set_state(d) }
NetworkClient.on("ultra_wake")       { |d| UltraBeasts.woke(d) }
NetworkClient.on("ultra_hit")        { |d| UltraBeasts.hit(d) }
NetworkClient.on("ultra_gone")       { |d| UltraBeasts.gone(d) }
NetworkClient.on("login_ok")         { |_d| GhostTown.logged_in }

EventHandlers.add(:on_enter_map, :ghost_town, proc { |_old| UltraBeasts.destroy_all })
EventHandlers.add(:on_frame_update, :ghost_town, proc { GhostTown.tick; UltraBeasts.tick })
