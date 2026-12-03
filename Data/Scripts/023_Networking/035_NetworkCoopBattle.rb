#===============================================================================
# NetworkCoop — team battles: two teamed-up players (034_NetworkTeam.rb) fight
# side by side, a Double battle with one Pokémon each, against the wild
# Pokémon or trainer either of them ran into (ServerStuff/handlers/team.js).
#
# HOW BOTH SCREENS STAY THE SAME
#   Both games run the whole battle. The one that started it (the initiator)
#   sends everything the other needs: the foes (already generated, boosted,
#   serialised), the battle rules, weather/terrain/backdrop/time, and its own
#   team; the partner answers with its team. Both then build exactly the same
#   battle, laid out the same way on both screens:
#       battler 0 (left)  = the leader's Pokémon   (trainer 0)
#       battler 2 (right) = the helper's Pokémon   (trainer 1)
#       battlers 1, 3     = the foes
#   with the same party order ([leader's party..., helper's party...]), so
#   every index means the same thing on both screens. The only difference is
#   which trainer is "you" (local_index, see pbPlayer / pbOwnedByPlayer?).
#
#   Each turn both send their choice; the server hands back both plus a seed,
#   and the battle's dice (network_rng, 033_NetworkBattleSync.rb) restart from
#   it, so the same moves roll the same numbers. Foe AI runs on both screens
#   off those same dice. Your partner's Pokémon is played from their choices.
#   At the end of each round both send their own team's progress (EXP,
#   moves, PP) and the leader the HP/status of every battler; both apply what
#   the other sent, so anything that ever did drift is put right before the
#   next turn.
#
# RULES
#   - Enemy Pokémon: all IVs 31, plus 252 EVs in 2 random stats.
#   - Wild battles: TWO_WILD_CHANCE% get a second wild Pokémon; 1 in
#     RARE_SECOND of those is a random Gen 5/6 non-legendary.
#   - Speed decides who moves first as usual.
#   - Bag: Poké Balls (wild battles; a catch goes to whoever threw it) and
#     items used on a Pokémon or battler (Potions, status heals, X items...).
#   - AFK: 20 seconds without a button press in the battle menus and the AI
#     plays for you until you press a button again.
#   - EXP is shared like any Double battle: each player's Pokémon that fought
#     (plus Exp. Share / Exp. All) gain it, on their own game.
#   - Run (wild battles): tried on both screens at the same moment.
#   - A partner who drops out (disconnects, crashes): their Pokémon carries on
#     under the AI so your battle can finish.
#   - Not a team battle (fought alone as usual): legendaries/mythicals, blood
#     bosses, battles with special rules, partner on another map or busy.
#===============================================================================
module NetworkCoop
  TWO_WILD_CHANCE = 50     # % of wild battles with a second wild Pokémon
  RARE_SECOND     = 200    # 1 in this: that second one is a random Gen 5/6
  AFK_SECONDS     = 20.0
  OFFER_WAIT      = 13.0   # seconds the initiator waits for the partner
  BUSY_GRACE      = 3.0    # seconds a busy partner gets to become free
  MOVE_WAIT       = 120.0  # seconds to wait for a partner's turn before going on alone
  SYNC_WAIT       = 180.0  # seconds to wait for a partner's end-of-round report (they
                           # may be deciding whether to learn a move)
  RULES_ALLOWED   = %w[size canLose canRun outcomeVar backdrop base environment
                       defaultWeather defaultTerrain battleAnims switchStyle]
  SPECIAL_SPECIES = /\A(BLOOD|BLACKTOSE)/

  @active = false
  @offer  = nil   # a partner's battle waiting for us: { data:, at: }

  module_function

  def active?; return @active; end

  #-----------------------------------------------------------------------------
  # Can this battle be a team battle?
  #-----------------------------------------------------------------------------
  def can_coop?
    return false if @active || !NetworkTeam.teamed?
    return false if !NetworkClient.connected? || !NetworkAuth.logged_in?
    return false if defined?(NetworkBattle) && NetworkBattle.active?
    return false if $PokemonGlobal.partner
    return false if (pbInSafari? rescue false) || (pbInBugContest? rescue false)
    return false if !NetworkOverworld.peer_spot(NetworkTeam.partner)   # not on our map
    return false if $game_temp.battle_rules.keys.any? { |k| !RULES_ALLOWED.include?(k.to_s) }
    return true
  end

  def special?(pkmn)
    sd = pkmn.species_data
    return true if %w[Legendary Mythical UltraBeast].any? { |f| sd.has_flag?(f) }
    return true if pkmn.species.to_s =~ SPECIAL_SPECIES
    return true if pkmn.shadowPokemon?
    return false
  end

  #-----------------------------------------------------------------------------
  # Hooked into WildBattle.start_core / TrainerBattle.start_core (bottom of
  # this file). nil = fight it the normal way.
  #-----------------------------------------------------------------------------
  def try_wild(args)
    payload = begin
      prepare_wild(args)
    rescue StandardError => e
      puts "[Coop] couldn't set up a team battle: #{e.message}"
      nil
    end
    return nil if !payload
    outcome = run_initiator(payload)
    return nil if outcome.nil?
    BattleCreationHelperMethods.set_outcome(outcome, payload['rules']['outcomeVar'] || 1)
    return outcome
  end

  def prepare_wild(args)
    return nil if !can_coop? || BattleCreationHelperMethods.skip_battle?
    foes = WildBattle.generate_foes(*args).map { |p| Marshal.load(Marshal.dump(p)) }
    return nil if foes.empty? || foes.length > 2 || foes.any? { |p| special?(p) }
    foes.push(second_wild(foes[0])) if foes.length == 1 && rand(100) < TWO_WILD_CHANCE
    foes.each { |p| boost(p) }
    rules = $game_temp.battle_rules
    return { 'kind' => 'wild', 'foes' => foes.map { |p| pack(p) },
             'rules' => rules_snapshot(rules), 'env' => env_snapshot(rules) }
  end

  def try_trainer(args)
    payload = begin
      prepare_trainer(args)
    rescue StandardError => e
      puts "[Coop] couldn't set up a team battle: #{e.message}"
      nil
    end
    return nil if !payload
    outcome = run_initiator(payload)
    return nil if outcome.nil?
    BattleCreationHelperMethods.set_outcome(outcome, payload['rules']['outcomeVar'] || 1, true)
    NetworkTeam.watch_badges if outcome == Battle::Outcome::WIN
    return outcome
  end

  def prepare_trainer(args)
    return nil if !can_coop? || BattleCreationHelperMethods.skip_battle?
    # Only trainers from PBS (an NPCTrainer handed in is a special one, like
    # the Ghost Trainer), except the one TrainerBattle.start stored up for a
    # double trainer battle
    waiting = $game_temp.waiting_trainer && $game_temp.waiting_trainer[0]
    return nil if args.any? { |a| a.is_a?(NPCTrainer) && !a.equal?(waiting) }
    trainers, _items, _party, _starts = TrainerBattle.generate_foes(*args)
    return nil if trainers.empty? || trainers.length > 2
    trainers = trainers.map { |t| Marshal.load(Marshal.dump(t)) }
    return nil if trainers.any? { |t| t.party.any? { |p| p.shadowPokemon? || p.species.to_s =~ SPECIAL_SPECIES } }
    trainers.each { |t| t.party.each { |p| boost(p) } }
    rules = $game_temp.battle_rules
    return {
      'kind' => 'trainer',
      'trainers' => trainers.map { |t|
        { 'type' => t.trainer_type.to_s, 'name' => t.name, 'items' => (t.items || []).map(&:to_s),
          'lose_text' => t.lose_text, 'party' => t.party.map { |p| pack(p) } }
      },
      'rules' => rules_snapshot(rules), 'env' => env_snapshot(rules)
    }
  end

  # The second wild Pokémon: usually another from this area's encounters,
  # rarely a random Gen 5/6 one
  def second_wild(first)
    level = first.level
    if rand(RARE_SECOND) == 0
      pool = []
      GameData::Species.each_species do |sp|   # base forms only
        next if ![5, 6].include?(sp.generation)
        next if %w[Legendary Mythical UltraBeast].any? { |f| sp.has_flag?(f) }
        next if sp.id.to_s =~ SPECIAL_SPECIES
        pool.push(sp.id)
      end
      return pbGenerateWildPokemon(pool.sample, level) if pool.any?
    end
    enc_type = $game_temp.encounter_type || ($PokemonEncounters.encounter_type rescue nil)
    enc = ($PokemonEncounters.choose_wild_pokemon(enc_type) rescue nil) if enc_type
    return pbGenerateWildPokemon(enc[0], enc[1]) if enc
    return pbGenerateWildPokemon(first.species, level)
  end

  # Enemy Pokémon: perfect IVs and 252 EVs in two random stats
  def boost(pkmn)
    GameData::Stat.each_main { |s| pkmn.iv[s.id] = Pokemon::IV_STAT_LIMIT }
    GameData::Stat.each_main { |s| pkmn.ev[s.id] = 0 }
    stats = []
    GameData::Stat.each_main { |s| stats.push(s.id) }
    stats.sample(2).each { |s| pkmn.ev[s] = Pokemon::EV_STAT_LIMIT }
    hp_full = pkmn.hp == pkmn.totalhp
    pkmn.calc_stats
    pkmn.hp = pkmn.totalhp if hp_full
  end

  #-----------------------------------------------------------------------------
  # What gets sent
  #-----------------------------------------------------------------------------
  def pack(pkmn)
    return { 'egg' => true, 'species' => pkmn.species.to_s } if pkmn.egg?
    d = NetworkTrade.serialize_pokemon(pkmn)
    d['personal_id'] = pkmn.personalID
    return d
  end

  def unpack(d)
    pkmn = nil
    pkmn = (NetworkTrade.deserialize_pokemon(d) rescue nil) if d && !d['egg']
    if !pkmn   # an Egg (or something unreadable) holds its party slot
      sp = d && GameData::Species.exists?(d['species'].to_s.to_sym) ? d['species'].to_s.to_sym : :PICHU
      pkmn = Pokemon.new(sp, 1)
      pkmn.steps_to_hatch = 1
      pkmn.name = _INTL("Egg")
      return pkmn
    end
    pkmn.personalID = d['personal_id'].to_i if d['personal_id']
    return pkmn
  end

  def my_team
    return $player.party.map { |p| pack(p) }
  end

  def my_info
    return {
      'name' => $player.name, 'type' => $player.trainer_type.to_s, 'id' => $player.id,
      'language' => $player.language, 'dex' => $player.pokedex.owned_count,
      'charm' => $bag.has?(:CATCHINGCHARM), 'exp_charm' => $bag.has?(:EXPCHARM),
      'exp_all' => ($player.has_exp_all || $bag.has?(:EXPALL)) ? true : false
    }
  end

  def rules_snapshot(rules)
    out = {}
    out['canLose']    = rules['canLose'] if !rules['canLose'].nil?
    out['canRun']     = rules['canRun'] if !rules['canRun'].nil?
    out['outcomeVar'] = rules['outcomeVar'] if rules['outcomeVar']
    return out
  end

  # The conditions prepare_battle would take from the initiator's map, so the
  # partner uses the same ones
  def env_snapshot(rules)
    weather = rules['defaultWeather']
    if weather.nil?
      weather = case GameData::Weather.get($game_screen.weather_type).category
                when :Rain, :Storm then :Rain
                when :Hail         then :Hail
                when :Sandstorm    then :Sandstorm
                when :Sun          then :Sun
                end
    end
    terrain = rules['defaultTerrain']
    if terrain.nil? && Settings::OVERWORLD_WEATHER_SETS_BATTLE_TERRAIN
      terrain = { Storm: :Electric, Fog: :Misty }[$game_screen.weather_type]
    end
    backdrop = rules['backdrop'] || $PokemonGlobal.nextBattleBack
    backdrop ||= "water" if $PokemonGlobal.surfing
    if !backdrop && $game_map.metadata
      back = $game_map.metadata.battle_background
      backdrop = back if back && back != ""
    end
    time = 0
    if $game_map.metadata&.battle_environment == :Cave
      time = 2
    elsif Settings::TIME_SHADING
      now = pbGetTimeNow
      time = PBDayNight.isNight?(now) ? 2 : PBDayNight.isEvening?(now) ? 1 : 0
    end
    return {
      'weather' => (weather || :None).to_s, 'terrain' => (terrain || :None).to_s,
      'environment' => (rules['environment'] || pbGetEnvironment).to_s,
      'backdrop' => backdrop || "indoor1", 'base' => rules['base'], 'time' => time
    }
  end

  #-----------------------------------------------------------------------------
  # Starting a team battle
  #-----------------------------------------------------------------------------
  # We started it: offer it to the partner. Returns the outcome, or nil if the
  # partner couldn't join (then it's fought alone).
  def run_initiator(payload)
    go = nil
    declined = false
    NetworkClient.on('coop_go')       { |d| go = d }
    NetworkClient.on('coop_declined') { |_| declined = true }
    NetworkClient.send_msg({ action: 'coop_offer', payload: payload, team: my_team, info: my_info })
    start = System.uptime
    loop do
      Graphics.update; Input.update; NetworkClient.update
      break if go || declined || !NetworkClient.connected?
      break if System.uptime - start > OFFER_WAIT
    end
    NetworkClient.off('coop_go')
    NetworkClient.off('coop_declined')
    return nil if !go
    return run_battle(go)
  end

  # The partner's battle came in
  def got_offer(d)
    @offer = { data: d, at: System.uptime }
  end

  # Each frame on the partner's side: join as soon as we're free
  def update
    o = @offer
    return if !o
    if !NetworkTeam.teamed? || @active
      decline(o, 'busy')
      return
    end
    if NetworkTeam.busy? || $player.able_pokemon_count == 0
      decline(o, 'busy') if System.uptime - o[:at] > BUSY_GRACE || $player.able_pokemon_count == 0
      return
    end
    @offer = nil
    go = nil
    gone = false
    NetworkClient.on('coop_go')        { |d| go = d }
    NetworkClient.on('coop_cancelled') { |_| gone = true }
    NetworkClient.send_msg({ action: 'coop_accept', battle_id: o[:data]['battle_id'], team: my_team, info: my_info })
    start = System.uptime
    loop do
      Graphics.update; Input.update; NetworkClient.update
      break if go || gone || !NetworkClient.connected? || System.uptime - start > OFFER_WAIT
    end
    NetworkClient.off('coop_go')
    NetworkClient.off('coop_cancelled')
    return if !go
    run_battle(go)
  end

  def decline(o, reason)
    @offer = nil
    NetworkClient.send_msg({ action: 'coop_decline', battle_id: o[:data]['battle_id'], reason: reason })
  end

  #-----------------------------------------------------------------------------
  # Both screens: build and run the battle
  #-----------------------------------------------------------------------------
  def run_battle(go)
    @active = true
    payload = go['payload'] || {}
    i_lead  = go['you_lead'] ? true : false
    mine    = i_lead ? go['leader'] : go['helper']
    theirs  = i_lead ? go['helper'] : go['leader']
    rules   = payload['rules'] || {}
    env     = payload['env'] || {}
    # Trainers: us (real party) and them (a copy of theirs)
    tt = theirs['info'] || {}
    ttype = (tt['type'] || '').to_sym
    ttype = $player.trainer_type if !GameData::TrainerType.exists?(ttype)
    partner = NPCTrainer.new(tt['name'] || theirs['name'] || _INTL("Partner"), ttype)
    partner.id       = tt['id'].to_i if tt['id']
    partner.language = tt['language'].to_i if tt['language']
    partner.party    = (theirs['team'] || []).map { |d| unpack(d) }
    trainers = i_lead ? [$player, partner] : [partner, $player]
    leader_party = i_lead ? $player.party : partner.party
    helper_party = i_lead ? partner.party : $player.party
    party1 = leader_party + helper_party
    starts = [0, leader_party.length]
    infos  = i_lead ? [mine['info'] || {}, tt] : [tt, mine['info'] || {}]
    # Foes
    foe_trainers = nil
    foe_items    = []
    if payload['kind'] == 'trainer'
      foe_trainers = []
      foe_party    = []
      foe_starts   = []
      (payload['trainers'] || []).each do |t|
        ftype = (t['type'] || '').to_sym
        ftype = :YOUNGSTER if !GameData::TrainerType.exists?(ftype)
        tr = NPCTrainer.new(t['name'].to_s, ftype)
        tr.items     = (t['items'] || []).map(&:to_sym).select { |i| GameData::Item.exists?(i) }
        tr.lose_text = t['lose_text'] if t['lose_text']
        tr.party     = (t['party'] || []).map { |d| unpack(d) }
        foe_trainers.push(tr)
        foe_items.push(tr.items)
        foe_starts.push(foe_party.length)
        tr.party.each { |p| foe_party.push(p) }
      end
    else
      foe_party  = (payload['foes'] || []).map { |d| unpack(d) }
      foe_starts = [0]
    end
    EventHandlers.trigger(:on_start_battle)
    # Size: one Pokémon each on our side; the foes send out 2 if they can
    foe_able = foe_party.count { |p| p.able? }
    foe_side = (foe_trainers && foe_trainers.length == 2) || foe_able >= 2 ? 2 : 1
    $game_temp.clear_battle_rules
    setBattleRule("2v#{foe_side}")
    setBattleRule("canLose") if rules['canLose']
    setBattleRule("cannotRun") if rules['canRun'] == false
    setBattleRule("setStyle")
    setBattleRule("weather", env['weather'].to_s.to_sym)         if env['weather']
    setBattleRule("terrain", env['terrain'].to_s.to_sym)         if env['terrain']
    setBattleRule("environment", env['environment'].to_s.to_sym) if env['environment']
    setBattleRule("backdrop", env['backdrop'])                   if env['backdrop']
    setBattleRule("base", env['base'])                           if env['base']
    can_lose = rules['canLose'] || false
    scene  = BattleCreationHelperMethods.create_battle_scene
    battle = Battle::Coop.new(scene, party1, foe_party, trainers, foe_trainers)
    battle.coop_setup(go['battle_id'], i_lead ? 0 : 1, go['seed'].to_i, theirs['name'].to_s, infos)
    battle.party1starts = starts
    battle.party2starts = foe_starts
    battle.ally_items   = []
    battle.items        = foe_items if foe_trainers
    BattleCreationHelperMethods.prepare_battle(battle)
    battle.switchStyle = false   # Set style: no "switch?" prompt only one screen would see
    battle.time        = env['time'].to_i if env['time']
    $game_temp.clear_battle_rules
    outcome = Battle::Outcome::UNDECIDED
    if foe_trainers
      pbBattleAnimation(pbGetTrainerBattleBGM(foe_trainers), 3, foe_trainers) do
        pbSceneStandby { outcome = battle.pbStartBattle }
        BattleCreationHelperMethods.after_battle(outcome, can_lose)
      end
    else
      pbBattleAnimation(pbGetWildBattleBGM(foe_party), (foe_party.length == 1) ? 0 : 2, foe_party) do
        pbSceneStandby { outcome = battle.pbStartBattle }
        BattleCreationHelperMethods.after_battle(outcome, can_lose)
      end
    end
    Input.update
    return outcome
  ensure
    battle&.coop_cleanup
    NetworkClient.send_msg({ action: 'coop_end', battle_id: go['battle_id'] }) rescue nil
    @active = false
  end
end

NetworkClient.on('coop_offer') { |d| NetworkCoop.got_offer(d) }
EventHandlers.add(:on_frame_update, :network_coop_offer, proc { NetworkCoop.update })

#===============================================================================
# The foe AI plays the foes on both screens (off the shared dice); your
# partner's Pokémon is played from their choices, not by the AI — unless
# they've dropped out of the battle.
#===============================================================================
class Battle::CoopAI < Battle::AI
  def pbDefaultChooseEnemyCommand(idxBattler)
    return if !@battle.opposes?(idxBattler) && !@battle.ai_may_play?(idxBattler)
    super
  end
end

#===============================================================================
# The team battle
#===============================================================================
class Battle::Coop < Battle
  attr_reader :coop_id, :local_index

  def network_rng; return @net_rng; end

  def coop_setup(id, local_index, seed, partner_name, infos)
    @coop_id       = id
    @local_index   = local_index
    @net_rng       = Random.new(seed)
    @partner_name  = partner_name
    @infos         = infos            # [leader info, helper info]
    @partner_gone  = false
    @afk           = false
    @afk_deadline  = nil
    @coop_run      = {}
    @moves_ready   = nil
    @switches      = []
    @syncs         = []
    @coop_thrower  = nil
    @battleAI      = Battle::CoopAI.new(self)
    NetworkClient.on('coop_moves_ready')  { |d| @moves_ready = d if d['battle_id'] == @coop_id }
    NetworkClient.on('coop_switch')       { |d| @switches.push(d) if d['battle_id'] == @coop_id }
    NetworkClient.on('coop_sync')         { |d| @syncs.push(d) if d['battle_id'] == @coop_id }
    NetworkClient.on('coop_partner_left') { |d| partner_left if d['battle_id'] == @coop_id }
  end

  def coop_cleanup
    %w[coop_moves_ready coop_switch coop_sync coop_partner_left].each { |e| NetworkClient.off(e) }
  end

  def partner_left
    return if @partner_gone
    @partner_gone = true
    @partner_note = true
  end

  def partner_gone?
    @partner_gone = true if !NetworkClient.connected?
    return @partner_gone
  end

  # The AI may play this player-side battler: ours while AFK, theirs once
  # they've gone
  def ai_may_play?(idxBattler)
    return true if partner_gone?
    return pbOwnedByPlayer?(idxBattler) && @afk_playing
  end

  #-----------------------------------------------------------------------------
  # Who "you" are on this screen
  #-----------------------------------------------------------------------------
  def pbPlayer
    return @player[@coop_thrower] if @coop_thrower
    return @player[@local_index || 0]
  end

  def pbOwnedByPlayer?(idxBattler)
    return false if opposes?(idxBattler)
    return pbGetOwnerIndexFromBattlerIndex(idxBattler) == (@local_index || 0)
  end

  def info_of(trainer_index)
    return (@infos && @infos[trainer_index]) || {}
  end

  def local_battlers
    return (0...@battlers.length).select { |i| @battlers[i] && pbOwnedByPlayer?(i) }
  end

  def remote_battlers
    return (0...@battlers.length).select { |i| @battlers[i] && !opposes?(i) && !pbOwnedByPlayer?(i) }
  end

  def pbDebugRun; return 0; end   # Ctrl-ending a battle on one screen only

  #-----------------------------------------------------------------------------
  # Command phase
  #-----------------------------------------------------------------------------
  def pbCommandPhase
    @command_phase = true
    @scene.pbBeginCommandPhase
    @battlers.each_with_index { |b, i| pbClearChoice(i) if b && pbCanShowCommands?(i) }
    2.times do |side|
      @megaEvolution[side].each_with_index { |e, i| @megaEvolution[side][i] = -1 if e >= 0 }
    end
    @coop_run = {}
    if @partner_note
      @partner_note = false
      pbDisplay(_INTL("{1} left the battle. The AI will play their Pokémon.", @partner_name))
    end
    # 1. Our choice: the menus, or the AI while AFK
    choose_local
    return (@command_phase = false) if decided?
    # 2. Swap choices with the partner
    exchange_choices
    return (@command_phase = false) if decided?
    # 3. The foes (and a partner who's gone) are played by the AI
    pbCommandPhaseLoop(false)
    @command_phase = false
  end

  def choose_local
    if @afk
      pbDisplayBrief(_INTL("Autopilot is on. Press a button to take over."))
      ai_choose(local_battlers)
      return
    end
    @afk_deadline = System.uptime + NetworkCoop::AFK_SECONDS
    timed_out = true
    catch(:coop_afk) do
      pbCommandPhaseLoop(true)
      timed_out = false
    end
    @afk_deadline = nil
    return if !timed_out
    # Nobody pressed anything for 20 seconds
    @scene.sprites["commandWindow"]&.resetBattleStateScreen rescue nil
    @scene.pbShowWindow(Battle::Scene::MESSAGE_BOX)
    @scene.pbSelectBattler(-1) rescue nil
    local_battlers.each { |i| pbCancelChoice(i) if @choices[i][0] == :UseItem || @choices[i][0] == :None }
    @afk = true
    pbDisplayBrief(_INTL("Autopilot is on. Press a button to take over."))
    ai_choose(local_battlers.select { |i| @choices[i][0] == :None && pbCanShowCommands?(i) })
  end

  # The AI picks for our battlers, with throwaway dice (the partner's screen
  # doesn't run this, so it mustn't touch the shared ones)
  def ai_choose(indices)
    saved = @net_rng
    @net_rng = Random.new
    @afk_playing = true
    indices.each do |i|
      next if @choices[i][0] != :None || !pbCanShowCommands?(i)
      @battleAI.pbDefaultChooseEnemyCommand(i)
    end
  ensure
    @afk_playing = false
    @net_rng = saved
  end

  # Called from Battle::Scene#pbUpdate every frame in the battle menus
  def coop_afk_tick
    return if !@afk_deadline
    if Input.press?(Input::USE) || Input.press?(Input::BACK) || Input.dir4 > 0
      @afk_deadline = System.uptime + NetworkCoop::AFK_SECONDS
      return
    end
    return if System.uptime < @afk_deadline
    @afk_deadline = nil
    throw :coop_afk
  end

  def any_button?
    return [Input::USE, Input::BACK, Input::ACTION, Input::UP, Input::DOWN, Input::LEFT, Input::RIGHT]
           .any? { |b| Input.trigger?(b) }
  end

  # Send ours, wait for theirs, then apply theirs and the turn's dice
  def exchange_choices
    entries = local_battlers.map { |i| pack_choice(i) }
    if partner_gone?
      @net_rng = Random.new
      return
    end
    @moves_ready = nil
    NetworkClient.send_msg({ action: 'coop_move', battle_id: @coop_id, turn: @turnCount, move: entries })
    start = System.uptime
    shown = false
    loop do
      @scene.pbUpdate
      NetworkClient.update
      if @afk && any_button?
        @afk = false
        pbDisplayBrief(_INTL("You're back in control!"))
      end
      break if @moves_ready || partner_gone?
      if !shown && System.uptime - start > 0.5
        @scene.pbDisplayMessage(_INTL("Waiting for {1}...", @partner_name), true)
        shown = true
      end
      if System.uptime - start > NetworkCoop::MOVE_WAIT
        partner_left
        break
      end
    end
    d = @moves_ready
    @moves_ready = nil
    if d
      @net_rng = Random.new(d['turn_seed'].to_i)
      theirs = (@local_index == 0) ? d['helper_move'] : d['leader_move']
      (theirs || []).each { |e| apply_choice(e) }
    else
      @net_rng = Random.new
    end
  end

  def pack_choice(i)
    c = @choices[i]
    data = case c[0]
           when :UseMove   then { 'a' => 'move', 'm' => c[1], 't' => c[3], 'mega' => pbRegisteredMegaEvolution?(i) }
           when :SwitchOut then { 'a' => 'switch', 's' => c[1] }
           when :UseItem   then { 'a' => 'item', 'i' => c[1].to_s, 't' => c[2], 'mv' => c[3] }
           when :Run       then { 'a' => 'run' }
           else                 { 'a' => 'none' }
           end
    data['idx'] = i
    return data
  end

  def apply_choice(e)
    i = e['idx'].to_i
    return if !remote_battlers.include?(i)
    return if @choices[i][0] != :None && e['a'] != 'none'   # forced (multi-turn move)
    case e['a']
    when 'move'
      pbRegisterMove(i, e['m'].to_i, false)
      @choices[i][3] = e['t'].to_i if e['t']
      pbRegisterMegaEvolution(i) if e['mega'] && pbCanMegaEvolve?(i)
    when 'switch'
      pbRegisterSwitch(i, e['s'].to_i)
    when 'item'
      item = e['i'].to_s.to_sym
      pbRegisterItem(i, item, e['t'], e['mv']) if GameData::Item.exists?(item)
    when 'run'
      @choices[i][0] = :Run
      @choices[i][1] = 0
      @choices[i][2] = nil
      @coop_run[i] = true
    end
  end

  #-----------------------------------------------------------------------------
  # Menus
  #-----------------------------------------------------------------------------
  def pbCommandMenu(idxBattler, firstAction)
    loop do
      ret = super
      next if ret == -2   # the debug menu would only change this screen
      if ret == -3        # quick Poké Ball button: becomes a Bag choice
        @quick_ball = true
        return 2
      end
      return ret
    end
  end

  # Run is tried on both screens at the start of the turn (pbAttackPhase)
  def pbRunMenu(idxBattler)
    if trainerBattle?
      pbDisplayPaused(_INTL("No! There's no running from a Trainer battle!"))
      return false
    end
    if !@canRun
      pbDisplayPaused(_INTL("You can't escape!"))
      return false
    end
    @choices[idxBattler][0] = :Run
    @choices[idxBattler][1] = 0
    @choices[idxBattler][2] = nil
    @coop_run[idxBattler] = true
    return true
  end

  # Balls (wild battles) and items used on a Pokémon or battler
  def pbItemMenu(idxBattler, firstAction)
    if @quick_ball
      @quick_ball = false
      ball = ($bag.pockets[3][$player.lastPokeballIndex][0] rescue nil)
      foes = allOtherSideBattlers(idxBattler)
      return false if !ball || foes.length != 1
      return false if !ItemHandlers.triggerCanUseInBattle(ball, foes[0].pokemon, foes[0], -1, firstAction, self, @scene)
      return pbRegisterItem(idxBattler, ball, foes[0].index, nil)
    end
    ret = false
    @scene.pbItemMenu(idxBattler, firstAction) do |item, useType, idxPkmn, idxMove, itemScene|
      next false if !item
      battler = pkmn = nil
      case useType
      when 1, 2
        next false if !ItemHandlers.hasBattleUseOnPokemon(item)
        battler = pbFindBattler(idxPkmn, idxBattler)
        pkmn    = pbParty(idxBattler)[idxPkmn]
        next false if !pbCanUseItemOnPokemon?(item, pkmn, battler, itemScene)
      when 3
        next false if !ItemHandlers.hasBattleUseOnBattler(item)
        battler = pbFindBattler(idxPkmn, idxBattler)
        pkmn    = battler.pokemon if battler
        next false if !pbCanUseItemOnPokemon?(item, pkmn, battler, itemScene)
      when 4
        next false if idxPkmn < 0
        battler = @battlers[idxPkmn]
        pkmn    = battler.pokemon if battler
      else
        itemScene.pbDisplay(_INTL("That can't be used in a team battle."))
        next false
      end
      next false if !pkmn
      next false if !ItemHandlers.triggerCanUseInBattle(item, pkmn, battler, idxMove,
                                                        firstAction, self, itemScene)
      next false if !pbRegisterItem(idxBattler, item, idxPkmn, idxMove)
      ret = true
      next true
    end
    return ret
  end

  #-----------------------------------------------------------------------------
  # Attack phase: Run attempts first, on both screens
  #-----------------------------------------------------------------------------
  def pbAttackPhase
    @coop_run.keys.sort.each do |i|
      next if decided? || !@battlers[i] || @battlers[i].fainted?
      ret = pbRun(i)
      return if ret > 0 || decided?
    end
    super
  end

  #-----------------------------------------------------------------------------
  # Replacements (faints, U-turn...): we choose ours, the partner's comes over
  # the network, the AI chooses the foes'
  #-----------------------------------------------------------------------------
  def pbSwitchInBetween(idxBattler, checkLaxOnly = false, canCancel = false)
    return super if opposes?(idxBattler)
    if pbOwnedByPlayer?(idxBattler)
      slot = if @afk
               saved = @net_rng
               @net_rng = Random.new
               begin
                 @battleAI.pbDefaultChooseNewEnemy(idxBattler)
               ensure
                 @net_rng = saved
               end
             else
               pbPartyScreen(idxBattler, checkLaxOnly, canCancel)
             end
      NetworkClient.send_msg({ action: 'coop_switch', battle_id: @coop_id, idx: idxBattler, slot: slot }) if !partner_gone?
      return slot
    end
    # The partner's battler
    start = System.uptime
    shown = false
    until partner_gone?
      NetworkClient.update
      if (d = @switches.find { |s| s['idx'].to_i == idxBattler })
        @switches.delete(d)
        return d['slot'].to_i
      end
      @scene.pbUpdate
      if !shown && System.uptime - start > 0.5
        @scene.pbDisplayMessage(_INTL("Waiting for {1}...", @partner_name), true)
        shown = true
      end
      partner_left if System.uptime - start > NetworkCoop::MOVE_WAIT
    end
    return @battleAI.pbDefaultChooseNewEnemy(idxBattler)
  end

  #-----------------------------------------------------------------------------
  # End of each round: swap reports, so both screens agree going into the
  # next turn
  #-----------------------------------------------------------------------------
  def pbEORSwitch(favorDraws = false)
    coop_round_sync if !decided? && !partner_gone?
    super
  end

  def coop_round_sync
    @sync_seq = (@sync_seq || 0) + 1
    seq = @sync_seq
    msg = { action: 'coop_sync', battle_id: @coop_id, round: seq, team: team_report }
    if @local_index == 0
      msg[:state] = @battlers.map { |b| b ? [b.hp, b.status.to_s, b.statusCount] : nil }
    end
    NetworkClient.send_msg(msg)
    start = System.uptime
    d = nil
    loop do
      NetworkClient.update
      d = @syncs.find { |s| s['round'].to_i == seq }
      break if d || partner_gone?
      if System.uptime - start > NetworkCoop::SYNC_WAIT
        partner_left
        break
      end
      @scene.pbUpdate
    end
    @syncs.reject! { |s| s['round'].to_i <= seq }
    return if !d
    apply_team_report(d['team'] || [])
    apply_state(d['state']) if d['state'] && @local_index != 0
  end

  # Our own Pokémon as they stand (their game's copy of them is fixed up)
  def team_report
    out = []
    eachInTeam(0, @local_index) do |pkmn, i|
      next if pkmn.egg?
      out.push({
        'slot' => i, 'exp' => pkmn.exp, 'hp' => pkmn.hp, 'status' => pkmn.status.to_s,
        'ev' => GameData::Stat.enum_for(:each_main).map { |s| pkmn.ev[s.id] },
        'moves' => pkmn.moves.map { |m| [m.id.to_s, m.pp, m.ppup] }
      })
    end
    return out
  end

  def apply_team_report(report)
    party = pbParty(0)
    stats = GameData::Stat.enum_for(:each_main).map(&:id)
    report.each do |r|
      i = r['slot'].to_i
      pkmn = party[i]
      next if !pkmn || pkmn.egg? || pbGetOwnerIndexFromPartyIndex(0, i) == @local_index
      battler = pbFindBattler(i)
      changed = false
      if r['exp'] && r['exp'].to_i != pkmn.exp
        pkmn.exp = r['exp'].to_i
        changed = true
      end
      (r['ev'] || []).each_with_index do |v, k|
        next if !stats[k] || pkmn.ev[stats[k]] == v.to_i
        pkmn.ev[stats[k]] = v.to_i
        changed = true
      end
      pkmn.calc_stats if changed
      (r['moves'] || []).each_with_index do |(id, pp, ppup), k|
        mid = id.to_s.to_sym
        next if !GameData::Move.exists?(mid)
        if !pkmn.moves[k] || pkmn.moves[k].id != mid
          pkmn.moves[k] = Pokemon::Move.new(mid)
          battler.moves[k] = Battle::Move.from_pokemon_move(self, pkmn.moves[k]) if battler
          changed = true
        end
        pkmn.moves[k].ppup = ppup.to_i
        pkmn.moves[k].pp   = pp.to_i
        battler.moves[k].pp = pp.to_i if battler && battler.moves[k].respond_to?(:pp=)
      end
      if !battler
        pkmn.hp = r['hp'].to_i if r['hp']
        st = (r['status'] || 'NONE').to_sym
        pkmn.status = st if GameData::Status.exists?(st) || st == :NONE
      end
      if battler && changed
        battler.pbUpdate(false)
        @scene.pbRefreshOne(battler.index)
      end
    end
  end

  # The leader's HP/status for every battler (the helper's screen follows it)
  def apply_state(state)
    state.each_with_index do |s, i|
      b = @battlers[i]
      next if !s || !b
      was_fainted = b.fainted?
      b.hp = s[0].to_i if b.hp != s[0].to_i
      st = s[1].to_s.to_sym
      if b.status != st && (GameData::Status.exists?(st) || st == :NONE)
        b.status = st
        b.statusCount = s[2].to_i
      end
      b.pbFaint if !was_fainted && b.fainted?
      @scene.pbRefreshOne(i)
    end
  end

  #-----------------------------------------------------------------------------
  # EXP: like any Double battle, each player's Pokémon gain it — on our screen
  # with the usual messages; the partner's copies silently (their own game
  # shows theirs), so stats that change mid-round match on both screens
  #-----------------------------------------------------------------------------
  def pbGainExp
    thrower = @coop_thrower
    @coop_thrower = nil
    @scene.pbWildBattleSuccess if wildBattle? && pbAllFainted?(1) && !pbAllFainted?(0)
    return if !@internalBattle || !@expGain
    p1 = pbParty(0)
    @battlers.each do |b|
      next unless b&.opposes?
      next if b.participants.length == 0
      next unless b.fainted? || b.captured
      @player.each_index do |t|
        bi = t * 2
        info = info_of(t)
        local = (t == @local_index)
        expAll = local ? ($player.has_exp_all || $bag.has?(:EXPALL)) : info['exp_all']
        numPartic = 0
        b.participants.each { |partic| numPartic += 1 if p1[partic]&.able? && pbIsOwner?(bi, partic) }
        expShare = []
        if !expAll
          eachInTeam(0, t) do |pkmn, i|
            next if !pkmn.able?
            next if !pkmn.hasItem?(:EXPSHARE) && GameData::Item.try_get(@initialItems[0][i]) != :EXPSHARE
            expShare.push(i)
          end
        end
        next unless numPartic > 0 || expShare.length > 0 || expAll
        others_msg = true
        [true, false].each do |fighters|
          eachInTeam(0, t) do |pkmn, i|
            next if !pkmn.able?
            fought = b.participants.include?(i) || expShare.include?(i)
            next if fought != fighters
            next if !fighters && !expAll
            if local && !fighters && others_msg
              pbDisplayPaused(_INTL("Your other Pokémon also gained Exp. Points!"))
              others_msg = false
            end
            pbGainEVsOne(i, b)
            if local
              pbGainExpOne(i, b, numPartic, expShare, expAll, fighters && !pkmn.shadowPokemon?)
            else
              coop_silent_exp(i, b, numPartic, expShare, expAll, t)
            end
          end
        end
      end
      b.participants = []
    end
  ensure
    @coop_thrower = thrower
  end

  # pbGainExpOne's sums for the partner's Pokémon, without messages, bars or
  # new moves (their game shows those; the round report brings the moves)
  def coop_silent_exp(idxParty, defeatedBattler, numPartic, expShare, expAll, t)
    pkmn = pbParty(0)[idxParty]
    growth_rate = pkmn.growth_rate
    return pkmn.calc_stats if pkmn.exp >= growth_rate.maximum_exp
    isPartic    = defeatedBattler.participants.include?(idxParty)
    hasExpShare = expShare.include?(idxParty)
    level = defeatedBattler.level
    a = level * defeatedBattler.pokemon.base_exp
    exp = 0
    if expShare.length > 0 && (isPartic || hasExpShare)
      if numPartic == 0
        exp = a / (Settings::SPLIT_EXP_BETWEEN_GAINERS ? expShare.length : 1)
      elsif Settings::SPLIT_EXP_BETWEEN_GAINERS
        exp = a / (2 * numPartic) if isPartic
        exp += a / (2 * expShare.length) if hasExpShare
      else
        exp = (isPartic) ? a : a / 2
      end
    elsif isPartic
      exp = a / (Settings::SPLIT_EXP_BETWEEN_GAINERS ? numPartic : 1)
    elsif expAll
      exp = a / 2
    end
    return if exp <= 0
    exp = (exp * 1.5).floor if Settings::MORE_EXP_FROM_TRAINER_POKEMON && trainerBattle?
    if Settings::SCALED_EXP_FORMULA
      exp /= 5
      levelAdjust = Math.sqrt((((2 * level) + 10.0) / (pkmn.level + level + 10.0))**5)
      exp = (exp * levelAdjust).floor
      exp += 1 if isPartic || hasExpShare
    else
      exp /= 7
    end
    owner = @player[t]
    if pkmn.owner.id != owner.id || (pkmn.owner.language != 0 && pkmn.owner.language != owner.language)
      exp = (pkmn.owner.language != 0 && pkmn.owner.language != owner.language) ? (exp * 1.7).floor : (exp * 1.5).floor
    end
    exp = exp * 3 / 2 if info_of(t)['exp_charm']
    i = Battle::ItemEffects.triggerExpGainModifier(pkmn.item, pkmn, exp)
    i = Battle::ItemEffects.triggerExpGainModifier(@initialItems[0][idxParty], pkmn, exp) if i < 0
    exp = i if i >= 0
    return if pkmn.shadowPokemon?
    final = growth_rate.add_exp(pkmn.exp, exp)
    return if final <= pkmn.exp
    pkmn.exp = final
    pkmn.calc_stats
    battler = pbFindBattler(idxParty)
    if battler
      battler.pbUpdate(false)
      @scene.pbRefreshOne(battler.index)
    end
  end

  #-----------------------------------------------------------------------------
  # Catching: a catch goes to whoever threw the ball
  #-----------------------------------------------------------------------------
  def pbUsePokeBallInBattle(item, idxBattler, userBattler)
    @coop_thrower = pbGetOwnerIndexFromBattlerIndex(userBattler.index)
    before = @caughtPokemon.length
    super
    # Caught by the partner: it's theirs, not stored on this game
    @caughtPokemon.slice!(before..-1) if @coop_thrower != @local_index && @caughtPokemon.length > before
  ensure
    @coop_thrower = nil
  end

  # The thrower's Pokédex and Catching Charm (critical captures)
  def pbCaptureCalc(pkmn, battler, catch_rate, ball)
    t = @coop_thrower || @local_index
    local = (t == @local_index)
    catch_rate = pkmn.species_data.catch_rate if !catch_rate
    if !pkmn.species_data.has_flag?("UltraBeast") || ball == :BEASTBALL
      catch_rate = Battle::PokeBallEffects.modifyCatchRate(ball, catch_rate, self, battler)
    else
      catch_rate /= 10
    end
    a = battler.totalhp
    b = battler.hp
    x = (((3 * a) - (2 * b)) * catch_rate.to_f) / (3 * a)
    if battler.status == :SLEEP || battler.status == :FROZEN
      x *= 2.5
    elsif battler.status != :NONE
      x *= 1.5
    end
    x = x.floor
    x = 1 if x < 1
    return 4 if x >= 255 || Battle::PokeBallEffects.isUnconditional?(ball, self, battler)
    y = (65_536 / ((255.0 / x)**0.1875)).floor
    if Settings::ENABLE_CRITICAL_CAPTURES
      numOwned = local ? $player.pokedex.owned_count : info_of(t)['dex'].to_i
      dex_modifier = if numOwned > 600 then 5
                     elsif numOwned > 450 then 4
                     elsif numOwned > 300 then 3
                     elsif numOwned > 150 then 2
                     elsif numOwned > 30 then 1
                     else 0
                     end
      charm = local ? $bag.has?(:CATCHINGCHARM) : info_of(t)['charm']
      dex_modifier *= 2 if charm
      c = x * dex_modifier / 12
      if c > 0 && pbRandom(256) < c
        @criticalCapture = true
        return 4 if pbRandom(65_536) < y
        return 0
      end
    end
    numShakes = 0
    4.times do |i|
      break if numShakes < i
      numShakes += 1 if pbRandom(65_536) < y
    end
    return numShakes
  end
end

#-------------------------------------------------------------------------------
# The AFK timer runs off the battle menus' frame updates
#-------------------------------------------------------------------------------
class Battle::Scene
  alias __coop__pbUpdate pbUpdate unless method_defined?(:__coop__pbUpdate)
  def pbUpdate(cw = nil)
    __coop__pbUpdate(cw)
    @battle.coop_afk_tick if @battle.respond_to?(:coop_afk_tick)
  end
end

#-------------------------------------------------------------------------------
# Battles either teammate starts become team battles when they can
#-------------------------------------------------------------------------------
class WildBattle
  class << self
    alias __coop__start_core start_core unless method_defined?(:__coop__start_core)
    def start_core(*args)
      ret = NetworkCoop.try_wild(args)
      return ret if !ret.nil?
      return __coop__start_core(*args)
    end
  end
end

class TrainerBattle
  class << self
    alias __coop__start_core start_core unless method_defined?(:__coop__start_core)
    def start_core(*args)
      ret = NetworkCoop.try_trainer(args)
      return ret if !ret.nil?
      return __coop__start_core(*args)
    end
  end
end
