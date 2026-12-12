#===============================================================================
# Auto Battle: with Options > Auto Battle on, the following Pokémon runs up to
# the nearest overworld wild Pokémon (Visible Overworld Wild Encounters,
# Data/Scripts/022_Plugins/006_Overworld_encounters) and fights it right there
# on the map, with no battle screen.
#
#   - It wins or loses based on level and type matchups (its moves against the
#     wild one's types, and the other way round), and takes some damage either
#     way. Once it's down to 25% HP it's tired; Options > Tired Style says what
#     happens then:
#       None   "Tired..." and it stops until it's healed above 50%
#       Heal   uses the first HP-healing item in the bag (bag order) on it,
#              again and again until it's above 50% (then None if none left)
#       Shift  the next party Pokémon above 50% HP takes the lead and follows
#              instead (None if there's none)
#       Death  keeps fighting down to 0 HP and faints (a win still counts, so
#              it can take one more down with it); the next Pokémon comes out.
#              Never the last one able to fight: that one acts as None.
#   - A win knocks the wild Pokémon out and gives 15% less Exp. than a normal
#     battle would (EXP_RATE; Lucky Egg, Exp. Charm, traded Pokémon and Exp.
#     All count as usual) and the same EVs (Pokérus too). Level-ups pop up in blue
#     text like the Exp. (no text box); new moves and evolutions happen as usual.
#   - A loss: "Too strong!" The wild Pokémon wanders off and isn't picked again.
#   - It leaves alone: shinies, legendaries / mythicals / Ultra Beasts, roamers
#     (including the server's roaming spawn), Halloween costume spawns, Pokémon
#     on water, and anything more than 5 levels above it.
#
# The player can keep walking: the follower catches up after the fight (or
# reappears behind the player if it gets left too far behind).
#===============================================================================
module AutoBattle
  SCAN_RANGE    = 7      # tiles away a wild Pokémon can be spotted
  MAX_PATH      = 14     # longest walk the follower will take to reach it
  LEVEL_GAP     = 5      # ignores wild Pokémon more levels above it than this
  TIRED_HP      = 0.25   # stops at or below this much HP...
  RESTED_HP     = 0.5    # ...until it's healed above this
  SCAN_EVERY    = 0.5    # seconds between looks around
  COOLDOWN      = 2.0    # seconds between fights
  LEASH         = 12     # gives up and comes back when the player is this far
  GIVE_UP_AFTER = 8.0    # seconds to reach a target, or to get back
  # the fight: [seconds in, who hits]
  HITS          = [[0.25, :follower], [0.7, :wild], [1.15, :follower],
                   [1.6, :wild], [2.05, :follower]]
  FIGHT_TIME    = 2.4
  FAINT_TIME    = 0.5
  EXP_RATE      = 0.85   # overworld fights give 15% less Exp. than a real battle

  DIRS = { 2 => [0, 1], 4 => [-1, 0], 6 => [1, 0], 8 => [0, -1] }

  WHITE = Color.new(248, 248, 248)
  GOLD  = Color.new(248, 216, 64)
  RED   = Color.new(248, 112, 96)
  BLUE  = Color.new(144, 184, 248)

  @state  = nil   # nil, :going, :fighting, :fainting, :returning
  @popups = []

  module_function

  def on?
    return $PokemonSystem && $PokemonSystem.auto_battle == 0
  end

  #-----------------------------------------------------------------------------
  # Tired Style: what a tired follower does
  #-----------------------------------------------------------------------------
  STYLE_NONE, STYLE_HEAL, STYLE_SHIFT, STYLE_DEATH = 0, 1, 2, 3

  # Items Heal may use (HP restorers only, so it never uses a Rare Candy or a
  # stone); which one is the first of these in the bag's own order
  HEAL_ITEMS = [:POTION, :SUPERPOTION, :HYPERPOTION, :MAXPOTION, :FULLRESTORE,
                :FRESHWATER, :SODAPOP, :LEMONADE, :MOOMOOMILK, :BERRYJUICE,
                :RAGECANDYBAR, :SWEETHEART, :ENERGYPOWDER, :ENERGYROOT,
                :ORANBERRY, :SITRUSBERRY]

  # the item handlers' messages go nowhere
  class SilentScene
    def method_missing(*_args); nil; end
    def respond_to_missing?(*_args); true; end
  end

  def style
    return ($PokemonSystem && $PokemonSystem.auto_tired_style) || STYLE_NONE
  end

  def tired?(pk)
    return true if pk.hp <= pk.totalhp * TIRED_HP
    return @tired && pk.hp <= pk.totalhp * RESTED_HP
  end

  def rested?(pk)
    return pk.hp > pk.totalhp * RESTED_HP
  end

  # stops fighting until it's rested (None)
  def rest(ev)
    return if @tired
    @tired = true
    popup(ev, _INTL("Tired..."), BLUE)
  end

  # Death: may it faint? Not if nobody else could come out
  def may_faint?(pk)
    return false if style != STYLE_DEATH
    return $player.able_party.any? { |p| !p.equal?(pk) }
  end

  def top_heal_item
    $bag.pockets.each do |pocket|
      next if !pocket
      pocket.each do |item, qty|
        return item if qty.to_i > 0 && HEAL_ITEMS.include?(item) && ItemHandlers.hasUseOnPokemon(item)
      end
    end
    return nil
  end

  # Heal: true if it's rested now
  def auto_heal(ev, pk)
    used = Hash.new(0)
    20.times do
      break if rested?(pk) || pk.fainted?
      item = top_heal_item
      break if !item
      break if !ItemHandlers.triggerUseOnPokemon(item, 1, pk, SilentScene.new)
      $bag.remove(item)
      used[item] += 1
    end
    used.each do |item, n|
      name = GameData::Item.get(item).name
      popup(ev, (n > 1) ? _INTL("{1} x{2}", name, n) : name, GOLD)
    end
    return false if !rested?(pk)
    @tired = false
    return true
  end

  # Shift: the next party Pokémon (after the follower, round the party) that's
  # rested takes the lead; true if one did
  def shift(ev, pk)
    party = $player.party
    i = party.index { |p| p.equal?(pk) }
    return false if !i
    j = (1...party.length).map { |k| (i + k) % party.length }.find do |k|
      p = party[k]
      p && !p.egg? && !p.fainted? && rested?(p)
    end
    return false if !j
    party[i], party[j] = party[j], party[i]
    @tired = false
    FollowingPkmn.refresh(false) rescue nil
    ev = follower || ev
    popup(ev, _INTL("Go, {1}!", party[i].name), GOLD)
    return true
  end

  # true if the follower may go on fighting
  def handle_tired(ev, pk)
    return true if !tired?(pk)
    case style
    when STYLE_HEAL  then return true if auto_heal(ev, pk)
    when STYLE_SHIFT
      return false if shift(ev, pk)   # the new one's checked next scan
    when STYLE_DEATH then return true if may_faint?(pk)
    end
    rest(ev)
    return false
  end

  # Death: it's out of HP
  def faint_follower(ev, pk)
    pk.hp = 0
    @tired = false
    pbSEPlay("Pkmn faint")
    popup(ev, _INTL("{1} fainted!", pk.name), RED) if ev
    FollowingPkmn.refresh(false) rescue nil
    nxt = FollowingPkmn.get_pokemon rescue nil
    popup(follower || ev, _INTL("Go, {1}!", nxt.name), GOLD) if nxt && (follower || ev)
  end

  #-----------------------------------------------------------------------------
  # Which spawns it may fight (decided when each one spawns)
  #-----------------------------------------------------------------------------
  def fightable?(pokemon, x, y)
    return false if !pokemon.is_a?(Pokemon) || pokemon.shiny?
    return false if $PokemonGlobal&.roamEncounter
    sd = pokemon.species_data
    return false if %w[Legendary Mythical UltraBeast].any? { |f| sd.has_flag?(f) }
    if defined?(NetworkRoamSpawn) && NetworkRoamSpawn.respond_to?(:active?) &&
       NetworkRoamSpawn.active? && pokemon.species == NetworkRoamSpawn.species_id
      return false
    end
    if defined?(HalloweenSpawns) &&
       (HalloweenSpawns.graphic("Graphics/Characters/Followers/", pokemon) rescue nil)
      return false
    end
    return false if $game_map.terrain_tag(x, y).can_surf
    return true
  end

  #-----------------------------------------------------------------------------
  # Checks
  #-----------------------------------------------------------------------------
  def calm_world?
    return false if !$scene.is_a?(Scene_Map) || !$game_temp || !$game_player
    return false if $game_temp.in_menu || $game_temp.in_battle || $game_temp.in_mini_update
    return false if $game_temp.message_window_showing || $game_temp.player_transferring
    return false if pbMapInterpreterRunning? || $game_player.move_route_forcing
    return false if $PokemonGlobal.battlingSpawnedPokemon
    return true
  end

  def follower
    return (FollowingPkmn.get_event rescue nil)
  end

  # the follower, if it's out and able to fight
  def ready_follower
    return nil if !FollowingPkmn.can_check? || !FollowingPkmn.active?
    ev = follower
    return nil if !ev || ev.transparent || ev.opacity == 0
    return nil if ev.map.map_id != $game_map.map_id
    return nil if $PokemonGlobal.surfing || $PokemonGlobal.diving
    pk = FollowingPkmn.get_pokemon
    return nil if !pk || pk.egg? || pk.fainted?
    return ev
  end

  def dist(a, b)
    return (a.x - b.x).abs + (a.y - b.y).abs
  end

  def alive?(t)
    return t && $game_map.events[t.id].equal?(t)
  end

  def adjacent(c)
    return DIRS.values.map { |dx, dy| [c.x + dx, c.y + dy] }
  end

  #-----------------------------------------------------------------------------
  # Walking: the first step (a direction) of the shortest walk from ev to one of
  # the goal tiles, 0 if it's on one already, nil if none is reachable
  #-----------------------------------------------------------------------------
  def first_step(ev, goals, limit)
    start = [ev.x, ev.y]
    return 0 if goals.include?(start)
    player = [$game_player.x, $game_player.y]
    first  = { start => nil }
    queue  = [start]
    old_through = ev.through
    ev.through = false
    begin
      until queue.empty?
        cur = queue.shift
        DIRS.each do |d, (dx, dy)|
          nxt = [cur[0] + dx, cur[1] + dy]
          next if first.key?(nxt) || nxt == player
          next if (nxt[0] - start[0]).abs + (nxt[1] - start[1]).abs > limit
          next unless ev.send(:location_passable?, nxt[0], nxt[1], 10 - d)
          first[nxt] = first[cur] || d
          return first[nxt] if goals.include?(nxt)
          queue.push(nxt)
        end
      end
    ensure
      ev.through = old_through
    end
    return nil
  end

  #-----------------------------------------------------------------------------
  # The fight
  #-----------------------------------------------------------------------------
  # best multiplier of attacker's damaging moves against defender's types
  def best_mult(attacker, defender)
    mults = attacker.moves.reject { |m| !m || m.status_move? || m.power.to_i <= 0 }
                          .map { |m| Effectiveness.calculate(m.type, *defender.types) }
    return mults.empty? ? 1.0 : mults.max
  end

  # [won?, HP lost]
  def outcome(pk, wild)
    gap    = wild.level - pk.level
    power  = best_mult(pk, wild)
    threat = best_mult(wild, pk)
    chance = 0.85 - (0.06 * gap)
    chance += 0.10 if power > 1
    chance -= 0.15 if power < 1
    chance -= 0.50 if power == 0
    won = rand < chance.clamp(0.05, 0.98)
    hurt = 0.05 + (0.02 * (gap + 5).clamp(0, 10))
    hurt *= 1.5 if threat > 1
    hurt *= 0.6 if threat < 1
    hurt = 0.02 if threat == 0
    hurt = (hurt * 2) + 0.10 if !won
    hurt *= 0.7 + (rand * 0.6)
    return [won, (pk.totalhp * hurt).ceil]
  end

  #-----------------------------------------------------------------------------
  # Rewards, like Battle#pbGainExpOne / pbGainEVsOne
  #-----------------------------------------------------------------------------
  def exp_for(pkmn, wild, fought)
    level = wild.level
    exp = level * wild.base_exp
    exp /= 2 if !fought   # Exp. All
    if Settings::SCALED_EXP_FORMULA
      exp /= 5
      adjust = Math.sqrt((((2 * level) + 10.0) / (pkmn.level + level + 10.0))**5)
      exp = (exp * adjust).floor
      exp += 1 if fought
    else
      exp /= 7
    end
    foreign_lang = pkmn.owner.language != 0 && pkmn.owner.language != $player.language
    if foreign_lang
      exp = (exp * 1.7).floor
    elsif pkmn.owner.id != $player.id
      exp = (exp * 1.5).floor
    end
    exp = exp * 3 / 2 if $bag.has?(:EXPCHARM)
    i = Battle::ItemEffects.triggerExpGainModifier(pkmn.item, pkmn, exp)
    exp = i if i >= 0
    return (exp * EXP_RATE).floor
  end

  def gain_evs(pkmn, wild)
    ev_yield = wild.evYield
    Battle::ItemEffects.triggerEVGainModifier(pkmn.item, pkmn, ev_yield)
    ev_yield.each_key { |s| ev_yield[s] *= 2 } if pkmn.pokerusStage >= 1
    total = 0
    GameData::Stat.each_main { |s| total += pkmn.ev[s.id] }
    GameData::Stat.each_main do |s|
      gain = ev_yield[s.id].to_i.clamp(0, Pokemon::EV_STAT_LIMIT - pkmn.ev[s.id])
      gain = gain.clamp(0, Pokemon::EV_LIMIT - total)
      pkmn.ev[s.id] += gain
      total += gain
    end
  end

  # gives Exp./EVs; returns [the follower's Exp., [[pokemon, old level], ...]]
  def reward(pk, wild)
    gainers = [[pk, true]]
    if $player.has_exp_all || $bag.has?(:EXPALL)
      $player.able_party.each { |p| gainers.push([p, false]) if !p.equal?(pk) }
    end
    main_exp = 0
    leveled  = []
    gainers.each do |p, fought|
      next if p.shadowPokemon?
      gain_evs(p, wild)
      exp = exp_for(p, wild, fought)
      final = p.growth_rate.add_exp(p.exp, exp)
      gained = final - p.exp
      main_exp = gained if fought
      if gained <= 0
        p.calc_stats
        next
      end
      old_level = p.level
      p.exp = final
      $stats.total_exp_gained += gained
      (p.level - old_level).times { p.changeHappiness("levelup") }
      p.calc_stats
      leveled.push([p, old_level]) if p.level > old_level
    end
    return [main_exp, leveled]
  end

  # Level-ups show as blue popups (no text box): over the follower for itself,
  # over the player for Exp. All party members, one after another
  def level_ups(leveled, main = nil)
    pbSEPlay("Pkmn level up")
    leveled.each_with_index do |(p, _), i|
      if main && p.equal?(main) && follower
        popup(follower, _INTL("Lv. {1}!", p.level), BLUE, 0.5 + (i * 0.4))
      else
        popup($game_player, _INTL("{1} Lv. {2}!", p.name, p.level), BLUE, 0.5 + (i * 0.4))
      end
    end
    leveled.each do |p, old_level|
      ((old_level + 1)..p.level).each do |lv|
        p.getMoveList.each { |m| pbLearnMove(p, m[1], true) if m[0] == lv }
      end
    end
    leveled.each do |p, _|
      new_species = p.check_evolution_on_level_up
      next if !new_species
      pbFadeOutInWithMusic do
        evo = PokemonEvolutionScene.new
        evo.pbStartScreen(p, new_species)
        evo.pbEvolution
        evo.pbEndScreen
      end
    end
    FollowingPkmn.refresh(false) rescue nil
  end

  #-----------------------------------------------------------------------------
  # Floating text over a character ("+120 Exp.", "Too strong!")
  #-----------------------------------------------------------------------------
  class Popup
    LIFE = 1.3

    def initialize(char, text, color, delay = 0)
      @char = char
      @delay = delay
      @viewport = Viewport.new(0, 0, Graphics.width, Graphics.height)
      @viewport.z = 99_998
      @sprite = Sprite.new(@viewport)
      @sprite.bitmap = Bitmap.new(160, 24)
      pbSetSmallFont(@sprite.bitmap)
      pbDrawOutlineText(@sprite.bitmap, 0, 0, 160, 24, text, color, Color.new(32, 32, 32), 1)
      @sprite.ox = 80
      @sprite.oy = 24
      @start = System.uptime
      update
    end

    def update
      return if disposed?
      t = System.uptime - @start - @delay
      @sprite.visible = (t >= 0)
      t = 0 if t < 0
      return dispose if t > LIFE || !$scene.is_a?(Scene_Map)
      @sprite.x = @char.screen_x
      @sprite.y = @char.screen_y - 30 - (t * 14).to_i
      @sprite.opacity = (t < LIFE - 0.4) ? 255 : (255 * (LIFE - t) / 0.4).to_i
    end

    def dispose
      return if disposed?
      @sprite.bitmap.dispose
      @sprite.dispose
      @viewport.dispose
      @sprite = nil
    end

    def disposed?
      return @sprite.nil?
    end
  end

  def popup(char, text, color = WHITE, delay = 0)
    @popups.push(Popup.new(char, text, color, delay))
  end

  #-----------------------------------------------------------------------------
  # Each frame
  #-----------------------------------------------------------------------------
  def update
    @popups.each(&:update)
    @popups.reject!(&:disposed?)
    return if @busy
    return if !$scene.is_a?(Scene_Map)
    if @state && (!on? || $game_map.map_id != @map_id || !ready_follower)
      return reset
    end
    return if !calm_world?
    now = System.uptime
    case @state
    when nil        then scan(now)
    when :going     then going(now)
    when :fighting  then fighting(now)
    when :fainting  then fainting(now)
    when :returning then returning(now)
    end
  end

  def scan(now)
    return if !on? || now < (@next_scan || 0)
    @next_scan = now + SCAN_EVERY
    ev = ready_follower
    return if !ev || ev.moving? || ev.jumping?
    return if dist(ev, $game_player) > 2   # not following properly right now
    pk = FollowingPkmn.get_pokemon
    return if !handle_tired(ev, pk)
    @tired = false
    targets = $game_map.events.values.select do |e|
      e.is_a?(Game_PokeEvent) && e.auto_ok && !e.auto_lost && e.pokemon &&
        !e.pokemon.shiny? && e.character_name != "" && !e.moving? &&
        dist(ev, e) <= SCAN_RANGE && e.pokemon.level <= pk.level + LEVEL_GAP
    end
    targets.sort_by { |e| dist(ev, e) }.each do |t|
      next if !first_step(ev, adjacent(t), MAX_PATH)
      return start(ev, t, now)
    end
  end

  def start(ev, t, now)
    @state  = :going
    @target = t
    @map_id = $game_map.map_id
    @since  = now
    ev.auto_battling = true
    @frozen_move_type = t.instance_variable_get(:@move_type)
    t.instance_variable_set(:@move_type, 0)   # stays put while it's fought
    ev.animation_id = Settings::EXCLAMATION_ANIMATION_ID
  end

  def going(now)
    ev = follower
    t  = @target
    return back(now) if !alive?(t)
    return snap if dist(ev, $game_player) > LEASH || now - @since > GIVE_UP_AFTER
    return if ev.moving? || ev.jumping? || t.moving?
    return fight(now) if dist(ev, t) == 1
    d = first_step(ev, adjacent(t), MAX_PATH + 4)
    return back(now) if !d || d == 0
    ev.move_through(d)
  end

  def fight(now)
    ev = follower
    t  = @target
    @state = :fighting
    @since = now
    @hits  = HITS.map(&:dup)
    pbTurnTowardEvent(ev, t)
    pbTurnTowardEvent(t, ev)
    @won, @hurt = outcome(FollowingPkmn.get_pokemon, t.pokemon)
    t.pokemon.play_cry(60) rescue nil
  end

  def hit(who)
    ev = follower
    t  = @target
    if who == :follower
      ev.jump(0, 0)
      mult = best_mult(FollowingPkmn.get_pokemon, t.pokemon)
      se = if Effectiveness.super_effective?(mult) then "Battle damage super"
           elsif Effectiveness.resistant?(mult) then "Battle damage weak"
           else "Battle damage normal"
           end
      pbSEPlay(se, 70)
      @blink = [t, System.uptime + 0.3]
    else
      t.jump(0, 0)
      pbSEPlay("Battle damage normal", 50)
      @blink = [ev, System.uptime + 0.3]
    end
  end

  def blink(now)
    return if !@blink
    char, till = @blink
    if now < till
      char.opacity = ((now * 16).to_i.even?) ? 90 : 255
    else
      char.opacity = 255
      @blink = nil
    end
  end

  def fighting(now)
    t = @target
    return back(now) if !alive?(t)
    elapsed = now - @since
    hit(@hits.shift[1]) while @hits.any? && elapsed >= @hits[0][0]
    blink(now)
    return if elapsed < FIGHT_TIME
    blink(now + 1)   # makes sure nobody's left see-through
    pk = FollowingPkmn.get_pokemon
    # Death: down to 0 (it faints once this fight's done, win or lose)
    @faint_after = may_faint?(pk) && pk.hp - @hurt <= 0
    pk.hp = @faint_after ? 1 : [pk.hp - @hurt, 1].max
    if @won
      @state = :fainting
      @since = now
      pbSEPlay("Pkmn faint")
    else
      t.auto_lost = true
      popup(t, _INTL("Too strong!"), RED)
      back(now)
      faint_now(pk)
    end
  end

  def fainting(now)
    t = @target
    return back(now) if !alive?(t)
    elapsed = now - @since
    t.opacity = (255 * (1 - (elapsed / FAINT_TIME))).to_i.clamp(0, 255)
    return if elapsed < FAINT_TIME
    wild = t.pokemon
    DittoExpAll.defeated([wild]) if defined?(DittoExpAll)
    unfreeze
    t.removeThisEventfromMap
    @target = nil
    $player.pokedex.register(wild) rescue nil
    ev = follower
    pk = FollowingPkmn.get_pokemon
    exp, leveled = reward(pk, wild)
    popup(ev, (exp > 0) ? _INTL("+{1} Exp.", exp) : _INTL("Win!"), (exp > 0) ? GOLD : WHITE)
    back(now)
    if leveled.any?
      @busy = true
      begin
        level_ups(leveled, pk)
      ensure
        @busy = false
      end
    end
    faint_now(pk)
  end

  # Death: the fight that took its last HP is over (it kept 1 HP till now, so
  # the win's Exp. and level-ups went through)
  def faint_now(pk)
    return if !@faint_after
    @faint_after = false
    faint_follower(follower, pk) if pk && !pk.fainted?
  end

  def back(now)
    unfreeze
    @state = :returning
    @since = now
  end

  def returning(now)
    ev = follower
    return snap if dist(ev, $game_player) > LEASH || now - @since > GIVE_UP_AFTER
    return if ev.moving? || ev.jumping?
    return release(ev) if dist(ev, $game_player) <= 1
    d = first_step(ev, adjacent($game_player), LEASH + 2)
    return snap if !d
    ev.move_through(d) if d != 0
  end

  #-----------------------------------------------------------------------------
  # Ending
  #-----------------------------------------------------------------------------
  def unfreeze
    t = @target
    if t && @frozen_move_type
      t.instance_variable_set(:@move_type, @frozen_move_type)
      t.opacity = 255 if alive?(t)
    end
    @frozen_move_type = nil
  end

  # back to following (snap = put it behind the player straight away)
  def release(ev = follower, snap = false)
    unfreeze
    if @faint_after   # Death, interrupted before its fight finished
      @faint_after = false
      pk = (FollowingPkmn.get_pokemon rescue nil)
      if pk && $game_temp.player_transferring
        pk.hp = 0   # the follower's refreshed by the transfer anyway
      elsif pk
        faint_follower(ev, pk)
        ev = follower
      end
    end
    @target = nil
    @state  = nil
    @blink  = nil
    @next_scan = System.uptime + COOLDOWN
    return if !ev
    ev.auto_battling = false
    ev.opacity = 255
    if snap
      ev.follow_leader($game_player, true)
    else
      pbTurnTowardEvent(ev, $game_player)
    end
    data = (FollowingPkmn.get_data rescue nil)
    if data
      data.x = ev.x
      data.y = ev.y
      data.current_map_id = ev.map.map_id
      data.direction = ev.direction
    end
  end

  def snap
    release(follower, true)
  end

  # something interrupted it (map change, option off, follower gone)
  def reset
    ev = follower
    same_map = ev && ev.map.map_id == $game_map.map_id && @map_id == $game_map.map_id
    release(ev, same_map)
  end
end

#===============================================================================
# Hooks
#===============================================================================
class Game_PokeEvent < Game_Event
  attr_accessor :auto_ok     # may be fought (set when it spawns)
  attr_accessor :auto_lost   # beat the follower: left alone after that
end

module AutoBattleSpawnTag
  def spawnPokeEvent(x, y, pokemon)
    before = @events.keys.max || -1
    ok = AutoBattle.fightable?(pokemon, x, y) rescue false
    ret = super
    key = @events.keys.max || -1
    @events[key].auto_ok = ok if key > before && @events[key].is_a?(Game_PokeEvent)
    return ret
  end
end
Game_Map.prepend(AutoBattleSpawnTag)

class Game_FollowingPkmn < Game_Follower
  attr_accessor :auto_battling

  alias __autobattle__follow_leader follow_leader unless method_defined?(:__autobattle__follow_leader)
  def follow_leader(*args)
    return if @auto_battling
    __autobattle__follow_leader(*args)
  end

  alias __autobattle__turn_towards_leader turn_towards_leader unless method_defined?(:__autobattle__turn_towards_leader)
  def turn_towards_leader(leader)
    return if @auto_battling
    __autobattle__turn_towards_leader(leader)
  end

  # a little quicker than the player while it's off fighting, so it catches up
  def move_speed=(val)
    super(@auto_battling ? [val + 1, 6].min : val)
  end
end

class Game_FollowerFactory
  alias __autobattle__map_transfer_followers map_transfer_followers unless method_defined?(:__autobattle__map_transfer_followers)
  def map_transfer_followers
    AutoBattle.release(AutoBattle.follower) if AutoBattle.instance_variable_get(:@state)
    __autobattle__map_transfer_followers
  end
end

EventHandlers.add(:on_frame_update, :auto_battle, proc { AutoBattle.update })

#===============================================================================
# Options > Auto Battle (off by default)
#===============================================================================
class PokemonSystem
  attr_writer :auto_battle
  def auto_battle; @auto_battle ||= 1; end   # 0 = on, 1 = off
end

MenuHandlers.add(:options_menu, :auto_battle, {
  "name"        => _INTL("Auto Battle"),
  "order"       => 66,
  "type"        => EnumOption,
  "parameters"  => [_INTL("On"), _INTL("Off")],
  "description" => _INTL("Your following Pokémon battles nearby overworld Pokémon by itself for Exp."),
  "get_proc"    => proc { next $PokemonSystem.auto_battle },
  "set_proc"    => proc { |value, _scene| $PokemonSystem.auto_battle = value }
})

# Options > Tired Style (right below Auto Battle): what a tired follower does
class PokemonSystem
  attr_writer :auto_tired_style
  def auto_tired_style; @auto_tired_style ||= 0; end   # AutoBattle::STYLE_*
end

MenuHandlers.add(:options_menu, :auto_tired_style, {
  "name"        => _INTL("Tired Style"),
  "order"       => 67,
  "type"        => EnumOption,
  "parameters"  => [_INTL("None"), _INTL("Heal"), _INTL("Shift"), _INTL("Death")],
  "description" => _INTL("Auto Battle, when your follower gets tired: None rests it, Heal uses your bag's healing items, Shift sends the next healthy Pokémon, Death fights on until it faints."),
  "get_proc"    => proc { next $PokemonSystem.auto_tired_style },
  "set_proc"    => proc { |value, _scene| $PokemonSystem.auto_tired_style = value }
})
