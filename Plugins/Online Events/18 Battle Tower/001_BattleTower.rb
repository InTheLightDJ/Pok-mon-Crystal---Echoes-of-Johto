#===============================================================================
# Battle Tower - endless challenges, one opponent behind each door
# (server: ServerStuff handlers/battle_tower.js)
#
# Maps (all named BATTLE TOWER):
#   280 lobby - the attendant who's too lazy to do her job ("TowerGirl", at the
#               only gap into the gated room) and Door1 to the elevator; the
#               score poster ("TowerBoard")
#   282 elevator   281 the floor: Door1-21 and the ELEVATOR
#   283 the room behind every door: the player comes in at the Enterance, the
#       opponent ("TowerFoe") comes out of the door across
#
# Talk to her: Battles Lv. 50 / Battles Lv. 100 / Card Duels / Triple Triad.
#   - Battles: pick 3 Pokémon; for the run they're copies at exactly that
#     level with no held items. No healing between doors, no Bag (not in
#     battle, not in the menu): it's over when the three are down.
#   - Card Duels: your active deck against premade decks, a tier stronger
#     every 3 doors (D C B A S, then Z for good).
#   - Triple Triad: 5 of your cards against opponents whose cards are level 7,
#     then 8, then 9 (every 7 doors). A perfect win (all 9 squares yours)
#     gives a random card.
# She follows you up until you're both back on the ground floor. Doors go in
# order (1 to 21); after the 21st the elevator takes you a floor up, to the
# same 21 doors again. Lose (or give up at the elevator) and she adds up your
# wins on the way down. No saving in the tower.
#
# Every win goes to the server: this month's board for each challenge (top
# three get 50 / 25 / 10 Server Tokens when the month ends on its first
# Saturday), and the longest runs ever go to the Hall of Records.
#
# Events (Script commands; _tools/battle_tower/build.rb sets them up):
#   TowerGirl  pbBattleTowerDesk        Door1 (280)  pbBattleTowerLobbyDoor
#   TowerBoard pbBattleTowerBoard       Doors (281)  pbBattleTowerDoor(n)
#   ELEVATOR   pbBattleTowerHallLift    Enterance (283) pbBattleTowerRoomExit
#   Elevator Enterance (282) pbBattleTowerLiftExit
#   autoruns:  pbBattleTowerLobbyArrive / pbBattleTowerLiftRide /
#              pbBattleTowerHallArrive / pbBattleTowerRoom
#===============================================================================
module TowerChallenge
  LOBBY = 280
  HALL  = 281
  LIFT  = 282
  ROOM  = 283
  MAPS  = [LOBBY, HALL, LIFT, ROOM]
  DOORS = 21
  TEAM_SIZE = 3
  GIRL = "TowerGirl"
  FOE  = "TowerFoe"
  # [x, y, direction]
  LOBBY_GATE = [12, 10, 8]   # inside the gate, just past her desk
  LOBBY_BACK = [12, 6, 2]    # out of Door1, coming back down
  LOBBY_OUT  = [12, 12, 8]   # outside the gate, facing her desk
  LIFT_IN    = [6, 8, 8]
  HALL_LIFT  = [16, 6, 2]
  ROOM_IN    = [8, 12, 8]
  FOE_DOOR   = [9, 5]
  # the opponent's walk from its door to the player, and back
  FOE_IN  = [PBMoveRoute::DOWN] * 6 + [PBMoveRoute::LEFT, PBMoveRoute::TURN_DOWN]
  FOE_OUT = [PBMoveRoute::RIGHT] + [PBMoveRoute::UP] * 6

  MODES = {
    "bt50"  => { level: 50 },
    "bt100" => { level: 100 },
    "cards" => {},
    "triad" => {}
  }
  MODE_ORDER = %w[bt50 bt100 cards triad]

  # Card Duels: a tier every TIER_DOORS doors (the last one for good after)
  TIER_DOORS = 3
  # [tier, [[deck, duelist, portrait]]]
  TCG_TIERS = [
    ["D", [[:SAMS_PRACTICE_DECK, "Sam", "sam"], [:SAMS_NORMAL_DECK, "Sam", "sam"],
           [:CHARMANDER_AND_FRIENDS_DECK, "Rookie", "question"], [:SQUIRTLE_AND_FRIENDS_DECK, "Rookie", "question"],
           [:BULBASAUR_AND_FRIENDS_DECK, "Rookie", "question"], [:LIGHTNING_AND_FIRE_DECK, "Aaron", "aaron"],
           [:WATER_AND_FIGHTING_DECK, "Aaron", "aaron"], [:GRASS_AND_PSYCHIC_DECK, "Aaron", "aaron"],
           [:IMAKUNI_DECK, "Imakuni?", "imakuni"]]],
    ["C", [[:ETCETERA_DECK, "Brittany", "brittany"], [:LONELY_FRIENDS_DECK, "Amanda", "amanda"],
           [:NAP_TIME_DECK, "Daniel", "daniel"], [:ANGER_DECK, "John", "john"],
           [:BLISTERING_POKEMON_DECK, "Andrew", "andrew"], [:LOVE_TO_BATTLE_DECK, "Jessica", "jessica"],
           [:FLYIN_POKEMON_DECK, "Joseph", "joseph"], [:LOVELY_NIDORAN_DECK, "David", "david"],
           [:BOOM_BOOM_SELFDESTRUCT_DECK, "Nicholas", "nicholas"], [:IM_RONALD_DECK, "Ronald", "ronald"]]],
    ["B", [[:KALEIDOSCOPE_DECK, "Heather", "heather"], [:FLOWER_GARDEN_DECK, "Kristin", "kristin"],
           [:FLAMETHROWER_DECK, "Adam", "adam"], [:RESHUFFLE_DECK, "Jonathan", "jonathan"],
           [:WATERFRONT_POKEMON_DECK, "Sara", "sara"], [:SOUND_OF_THE_WAVES_DECK, "Joshua", "joshua"],
           [:PIKACHU_DECK, "Jennifer", "jennifer"], [:POWER_GENERATOR_DECK, "Brandon", "brandon"],
           [:MUSCLES_FOR_BRAINS_DECK, "Chris", "chris"], [:HEATED_BATTLE_DECK, "Michael", "michael"],
           [:HARD_POKEMON_DECK, "Matthew", "matthew"], [:EXCAVATION_DECK, "Ryan", "ryan"],
           [:GHOST_DECK, "Robert", "robert"], [:STRANGE_POWER_DECK, "Stephanie", "stephanie"],
           [:POISON_DECK, "Erik", "erik"], [:POWERFUL_RONALD_DECK, "Ronald", "ronald"]]],
    ["A", [[:FLOWER_POWER_DECK, "Nikki", "nikki"], [:FIRE_CHARGE_DECK, "Ken", "ken"],
           [:GO_GO_RAIN_DANCE_DECK, "Amy", "amy"], [:ZAPPING_SELFDESTRUCT_DECK, "Isaac", "isaac"],
           [:FIRST_STRIKE_DECK, "Mitch", "mitch"], [:ROCK_CRUSHER_DECK, "Gene", "gene"],
           [:STRANGE_PSYSHOCK_DECK, "Murray", "murray"], [:WONDERS_OF_SCIENCE_DECK, "Rick", "rick"],
           [:INVINCIBLE_RONALD_DECK, "Ronald", "ronald"]]],
    ["S", [[:LEGENDARY_MOLTRES_DECK, "Courtney", "courtney"], [:LEGENDARY_ZAPDOS_DECK, "Steve", "steve"],
           [:LEGENDARY_ARTICUNO_DECK, "Jack", "jack"], [:LEGENDARY_DRAGONITE_DECK, "Rod", "rod"]]],
    ["Z", [[:LEGENDARY_RONALD_DECK, "Ronald", "ronald"], [:SHADOW_DARKNESS_DECK, "???", "question"],
           [:LEGENDARY_MOLTRES_DECK, "Courtney", "courtney"], [:LEGENDARY_ZAPDOS_DECK, "Steve", "steve"],
           [:LEGENDARY_ARTICUNO_DECK, "Jack", "jack"], [:LEGENDARY_DRAGONITE_DECK, "Rod", "rod"]]]
  ]

  # Triple Triad: card level 7, 8, 9 (TRIAD_DOORS doors each); the band of
  # every card (weakest to strongest) each level's hands come from
  TRIAD_DOORS = 7
  TRIAD_BANDS = { 7 => [0.55, 0.80], 8 => [0.70, 0.92], 9 => [0.85, 1.0] }

  # Battles: the Battle Tower Pokémon list (PBS/battle_tower_pokemon.txt, weakest
  # first; the vanilla Battle Factory's ranges): a set every 7 wins
  BT_TABLE_50  = [[0, 173], [174, 272], [273, 371], [372, 491], [492, 610], [611, 729], [730, 849], [372, 881]]
  BT_TABLE_100 = [[372, 491], [492, 610], [611, 729], [730, 849], [372, 881], [372, 881], [372, 881], [372, 881]]
  BT_IVS = [3, 6, 9, 12, 15, 21, 31, 31]
  # door 7 and 14 of a floor: a Gym Leader; door 21: the Elite Four / Champion
  LEADERS = %w[LEADER_Falkner LEADER_Bugsy LEADER_Whitney LEADER_Morty LEADER_Chuck LEADER_Jasmine
               LEADER_Pryce LEADER_Clair LEADER_Brock LEADER_Misty LEADER_LtSurge LEADER_Erika
               LEADER_Janine LEADER_Sabrina LEADER_Blaine LEADER_Blue]
  ELITE = %w[ELITEFOUR_Will ELITEFOUR_Bruno ELITEFOUR_Koga ELITEFOUR_Karen CHAMPION_Lance]
  TRAINERS = %w[BEAUTY BIKER BIRDKEEPER BLACKBELT BOARDER BUGCATCHER BURGLAR CAMPER COOLTRAINER_F
                COOLTRAINER_M FIREBREATHER FISHERMAN GENTLEMAN GUITARIST HIKER JUGGLER KIMONOGIRL
                LASS MEDIUM OFFICER PICNICKER POKEFAN_F POKEFAN_M POKEMANIAC PSYCHIC SAGE SAILOR
                SCHOOLBOY SCIENTIST SKIER SUPERNERD SWIMMER_F SWIMMER_M TEACHER YOUNGSTER]
  NAMES_M = %w[Alan Brady Cole Dante Eli Finn Gabe Hugo Ivan Jace Kurt Leon Milo Nate Oscar Pete
               Quinn Reid Seth Theo Uri Vince Wade Xavi Yuri Zane]
  NAMES_F = %w[Ada Bree Cleo Dana Edie Faye Gwen Hana Iris Jade Kira Lena Maya Nora Opal Piper
               Rosa Sage Tess Uma Vera Wren Yara Zoe Mira Lily]
  @run = nil
  @board = nil
  @triad_board = nil
  @triad_cards = nil
  @bag_patched = false

  module_function

  def run = @run
  def active? = !@run.nil?

  # (in the player's language: not kept in constants)
  def mode_name(mode)
    case mode
    when "bt50"  then _INTL("Battles Lv. 50")
    when "bt100" then _INTL("Battles Lv. 100")
    when "cards" then _INTL("Card Duels")
    when "triad" then _INTL("Triple Triad")
    else mode.to_s
    end
  end

  def intro_line
    [_INTL("So you made it this far. Not for long."),
     _INTL("This room is mine. Let's see you take it."),
     _INTL("I've been waiting behind that door all day!"),
     _INTL("No items, no healing. Just us."),
     _INTL("Every door gets harder. This one's mine."),
     _INTL("You look tired. Good.")].sample
  end

  def lose_line
    [_INTL("Fine... the next door won't be so easy."),
     _INTL("I'll be back behind that door tomorrow."),
     _INTL("Go on, then. Keep climbing."),
     _INTL("Hmph. You earned that one.")].sample
  end

  def online?
    defined?(NetworkAuth) && NetworkAuth.logged_in?
  rescue StandardError
    false
  end

  def send_msg(msg)
    NetworkClient.send_msg(msg) if online?
  rescue StandardError
    nil
  end

  # wins -> [floor, door] of the last one won (0 wins: floor 1, door 0)
  def place(wins)
    return [1, 0] if wins <= 0
    [((wins - 1) / DOORS) + 1, ((wins - 1) % DOORS) + 1]
  end

  def place_text(wins)
    f, d = place(wins)
    _INTL("Floor {1}, Door {2}", f, d)
  end

  def event_named(name)
    $game_map.events.values.find { |e| e.name == name }
  end

  # no Bag on the pause menu while a battle run's on
  def no_bag? = @run && @run[:level]

  def patch_bag
    return if @bag_patched || !defined?(MenuHandlers)
    MenuHandlers.each(:pause_menu) do |option, hash|
      next if option != :bag
      old = hash["condition"]
      hash["condition"] = proc { |*a| next false if TowerChallenge.no_bag?; next old ? old.call(*a) : true }
    end
    @bag_patched = true
  end

  # a scripted transfer, like the Transfer Player command (the last thing a
  # script does: the map changes right after)
  def go(map, x, y, dir)
    # finish the step onto the door first: a transfer mid-step slides the
    # player from the old map's spot to the new one
    timer = System.uptime
    pbWait(0.02) while $game_player.moving? && System.uptime - timer < 1
    $game_temp.player_new_map_id    = map
    $game_temp.player_new_x         = x
    $game_temp.player_new_y         = y
    $game_temp.player_new_direction = dir
    $game_temp.player_transferring  = true
    Graphics.freeze
    $game_temp.transition_processing = true
    $game_temp.transition_name       = ""
  end

  def wait_route(ev)
    return unless ev
    timer = System.uptime
    pbWait(0.05) while ev.move_route_forcing && System.uptime - timer < 8
  end

  #-----------------------------------------------------------------------------
  # The desk
  #-----------------------------------------------------------------------------
  def desk(girl)
    if @run
      pbMessage(_INTL("...You're still in the middle of a challenge."))
      return
    end
    pbMessage(_INTL("*yawn*... Welcome to the Battle Tower. I'm supposed to be the attendant here, but honestly I'm too tired to do my job."))
    loop do
      cmds = MODE_ORDER.map { |m| mode_name(m) } + [_INTL("Score Board"), _INTL("Rules"), _INTL("No thanks")]
      c = pbMessage(_INTL("Are you here for battles, cards or Triad?"), cmds, cmds.length)
      if c < MODE_ORDER.length
        return if try_start(MODE_ORDER[c], girl)
        next
      end
      case cmds[c]
      when _INTL("Score Board") then show_board
      when _INTL("Rules")       then rules
      else
        pbMessage(_INTL("Okay. I'll be right here. Probably asleep."))
        return
      end
    end
  end

  def rules
    pbMessage(_INTL("There's a door for every opponent, 21 on a floor. Win and you take the next door. Win all 21 and the elevator takes you up a floor."))
    pbMessage(_INTL("Battles: 3 Pokémon, all set to the same level, no held items, no Bag. No healing between doors. When your three are down, it's over."))
    pbMessage(_INTL("Card Duels: your deck against harder and harder decks. Triple Triad: level 7 cards and up, and a perfect win gets you a random card."))
    pbMessage(_INTL("No saving in the tower. The best runs this month win Server Tokens: 50, 25 and 10, on the first Saturday of the month."))
  end

  def try_start(mode, girl)
    info = MODES[mode]
    team = nil
    if info[:level]
      team = choose_team(info[:level])
      return false unless team
    elsif mode == "cards"
      unless defined?(pbTCGHasDeck?) && pbTCGHasDeck?
        pbMessage(_INTL("You need a deck for Card Duels. Build one first."))
        return false
      end
    elsif mode == "triad"
      unless pbCanTriadDuel?
        pbMessage(_INTL("You need at least 5 Triad cards for that."))
        return false
      end
    end
    unless online?
      return false unless pbConfirmMessage(_INTL("You're not connected, so your wins won't go on the boards. Go up anyway?"))
    end
    return false unless pbConfirmMessage(_INTL("{1}. There's no saving in the tower. Ready?", mode_name(mode)))
    start(mode, team, girl)
    true
  end

  # 3 Pokémon (not eggs, different species) => copies at the level, no items
  def choose_team(level)
    rules = PokemonRuleSet.new(TEAM_SIZE)
    rules.addPokemonRule(NonEggRestriction.new)
    rules.addTeamRule(SpeciesClause.new)
    unless rules.hasValidTeam?($player.party)
      pbMessage(_INTL("You need {1} Pokémon of different species for that.", TEAM_SIZE))
      return nil
    end
    pbMessage(_INTL("Pick {1} Pokémon. For the challenge they'll be Lv. {2} and won't hold items.", TEAM_SIZE, level))
    chosen = nil
    pbFadeOutIn do
      scene = PokemonParty_Scene.new
      screen = PokemonPartyScreen.new(scene, $player.party)
      chosen = screen.pbPokemonMultipleEntryScreenEx(rules)
    end
    return nil if !chosen || chosen.length < TEAM_SIZE
    chosen.map do |orig|
      pk = Marshal.load(Marshal.dump(orig))
      pk.item = nil
      pk.level = level
      pk.calc_stats
      pk.heal
      pk
    end
  end

  def start(mode, team, girl)
    patch_bag
    @run = { mode: mode, level: MODES[mode][:level], floor: 1, door: 1, wins: 0,
             lost: false, over: false, lift: nil, fought: true, back: nil,
             save_disabled: $game_system.save_disabled }
    if team
      @run[:party] = $player.party
      $player.party = team
      FollowingPkmn.refresh(false) rescue nil
    end
    $game_system.save_disabled = true
    send_msg({ action: "tower_start", mode: mode })
    pbMessage(_INTL("Okay, okay... follow me. I have to take you up anyway."))
    pbFadeOutIn do
      if girl
        $game_temp.followers.add_follower(girl, GIRL)
        girl.erase
      end
      $game_player.moveto(LOBBY_GATE[0], LOBBY_GATE[1])
      $game_player.turn_up
      $game_map.refresh
    end
  end

  # gives the player's own party back (a battle run's copies go)
  def restore_party
    return unless @run && @run[:party]
    $player.party = @run[:party]
    @run[:party] = nil
    FollowingPkmn.refresh(false) rescue nil
  end

  # the run's over (lost / gave up): the server adds it up
  def end_run
    return unless @run && !@run[:over]
    @run[:over] = true
    restore_party
    send_msg({ action: "tower_end", mode: @run[:mode] })
  end

  # back on the ground floor (or pulled out of the tower): all gone
  def finish
    return unless @run
    end_run
    $game_system.save_disabled = @run[:save_disabled]
    $game_temp.followers.remove_follower_by_name(GIRL) rescue nil
    @run = nil
  end

  #-----------------------------------------------------------------------------
  # Getting around
  #-----------------------------------------------------------------------------
  def lobby_door
    unless @run
      pbMessage(_INTL("It's locked."))
      return
    end
    @run[:lift] = :up
    @run[:new_floor] = true
    pbSEPlay("Door enter")
    go(LIFT, *LIFT_IN)
  end

  def lift_ride
    return unless @run && @run[:lift]
    pbSEPlay("Elevator moving")
    pbWait(1.6)
    pbSEPlay("Elevator end")
    pbWait(0.3)
    if @run[:lift] == :up
      pbMessage(_INTL("Floor {1}.", @run[:floor]))
    else
      pbMessage(_INTL("Ground floor."))
    end
  end

  def lift_exit
    unless @run
      go(LOBBY, *LOBBY_OUT)
      return
    end
    pbSEPlay("Door exit")
    if @run[:lift] == :up
      go(HALL, *HALL_LIFT)
    else
      go(LOBBY, *LOBBY_BACK)
    end
  end

  def hall_arrive
    return unless @run
    if @run[:new_floor]
      @run[:new_floor] = false
      pbMessage(_INTL("Floor {1}. The doors go in order: start with Door 1.", @run[:floor]))
    elsif @run[:over]
      pbMessage(_INTL("That's it for this run. Back to the elevator."))
    elsif @run[:door] > DOORS
      pbMessage(_INTL("Every door on Floor {1} is done! The elevator goes up.", @run[:floor]))
    end
  end

  def door(n)
    unless @run
      pbMessage(_INTL("It's locked."))
      return
    end
    if @run[:over]
      pbMessage(_INTL("Your challenge is over. Head back to the elevator."))
    elsif @run[:door] > DOORS
      pbMessage(_INTL("You've won every room on this floor. Take the elevator up."))
    elsif n < @run[:door]
      pbMessage(_INTL("You already won in there."))
    elsif n > @run[:door]
      pbMessage(_INTL("It's locked. Door {1} is next.", @run[:door]))
    else
      ev = event_named("Door#{n}")
      if ev && ev.y <= 5
        @run[:back] = [ev.x, ev.y + 1, 2]
      elsif ev
        @run[:back] = [ev.x, ev.y - 1, 8]
      else
        @run[:back] = HALL_LIFT
      end
      @run[:fought] = false
      pbSEPlay("Door enter")
      go(ROOM, *ROOM_IN)
    end
  end

  def room_exit
    unless @run
      go(LOBBY, *LOBBY_OUT)
      return
    end
    unless @run[:fought]
      pbMessage(_INTL("Someone's coming..."))
      return
    end
    pbSEPlay("Door exit")
    go(HALL, *(@run[:back] || HALL_LIFT))
  end

  def hall_lift
    return pbMessage(_INTL("The elevator's not running.")) unless @run
    if @run[:over]
      tally
      @run[:lift] = :down
    elsif @run[:door] > DOORS
      @run[:floor] += 1
      @run[:door] = 1
      @run[:lift] = :up
      @run[:new_floor] = true
    else
      return unless pbConfirmMessage(_INTL("Give up the challenge? Your {1} wins still count.", @run[:wins]))
      end_run
      tally
      @run[:lift] = :down
    end
    pbSEPlay("Door enter")
    go(LIFT, *LIFT_IN)
  end

  def tally
    w = @run[:wins]
    if w <= 0
      pbMessage(_INTL("Zero wins. ...Don't worry, I won't tell anyone."))
    else
      pbMessage(_INTL("Let's see... {1}. That's {2} wins in a row in {3}!", place_text(w), w, mode_name(@run[:mode])))
    end
  end

  def lobby_arrive
    return unless @run && @run[:lift] == :down
    pbMessage(_INTL("And we're down. I'm going back to my desk now."))
    pbFadeOutIn do
      finish
      if (girl = event_named(GIRL))
        girl.instance_variable_set(:@erased, false)
        girl.refresh
      end
      $game_player.moveto(LOBBY_OUT[0], LOBBY_OUT[1])
      $game_player.turn_up
      $game_map.refresh
    end
    pbMessage(_INTL("Come back anytime. I'll be... resting my eyes."))
  end

  #-----------------------------------------------------------------------------
  # Behind the door
  #-----------------------------------------------------------------------------
  def room
    return unless @run && !@run[:fought]
    @run[:fought] = true
    foe = make_foe
    ev = event_named(FOE)
    if ev
      ev.character_name = foe[:charset]
      ev.moveto(*FOE_DOOR)
      ev.turn_down
      pbSEPlay("Door exit")
      pbMoveRoute(ev, FOE_IN)
      wait_route(ev)
    end
    pbMessage(_INTL("{1}: {2}", foe[:name], foe[:intro]))
    won = case @run[:mode]
          when "cards" then fight_cards(foe)
          when "triad" then fight_triad(foe)
          else              fight_battle(foe)
          end
    if won
      @run[:wins] += 1
      send_msg({ action: "tower_win", mode: @run[:mode] })
      pbMessage(_INTL("{1}: {2}", foe[:name], foe[:lose]))
      if ev
        pbMoveRoute(ev, FOE_OUT)
        wait_route(ev)
        pbSEPlay("Door exit")
        ev.character_name = ""
      end
      triad_prize(foe) if @run[:mode] == "triad" && @triad_perfect
      if @run[:door] >= DOORS
        @run[:door] = DOORS + 1
        pbMessage(_INTL("That was the last room on Floor {1}! {2} wins in a row. Take the elevator up.", @run[:floor], @run[:wins]))
      else
        pbMessage(_INTL("Door {1} cleared! {2} wins in a row. Door {3} is next.", @run[:door], @run[:wins], @run[:door] + 1))
        @run[:door] += 1
      end
    else
      end_run
      pbMessage(_INTL("Your challenge is over. Head back to the elevator and she'll add up your wins."))
    end
  end

  # the door's opponent: { name, charset, intro, lose, trainer / deck / cards }
  def make_foe
    n = @run[:wins]   # doors won before this one
    door = @run[:door]
    boss = @run[:level] && (door == 7 || door == 14 || door == DOORS)
    type = nil
    if boss
      type = (door == DOORS ? ELITE : LEADERS).sample.to_sym
      name = type.to_s.split("_", 2)[1].to_s.gsub("LtSurge", "Lt. Surge")
    end
    type = name = nil if type && !GameData::TrainerType.exists?(type)
    type ||= TRAINERS.map(&:to_sym).select { |t| GameData::TrainerType.exists?(t) }.sample
    female = type && GameData::TrainerType.get(type).gender == 1
    name ||= (female ? NAMES_F : NAMES_M).sample
    charset = GameData::TrainerType.charset_filename_brief(type) rescue nil
    charset = "NPC 01" if nil_or_empty?(charset) || !pbResolveBitmap("Graphics/Characters/#{charset}")
    foe = { name: name, charset: charset, intro: intro_line, lose: lose_line, type: type }
    case @run[:mode]
    when "cards"
      tier = TCG_TIERS[[n / TIER_DOORS, TCG_TIERS.length - 1].min]
      deck, duelist, portrait = tier[1].select { |d| TCG::DECKS[d[0]] }.sample || [:SAMS_NORMAL_DECK, "Sam", "sam"]
      foe.merge!(name: _INTL(duelist), deck: deck, portrait: portrait, tier: tier[0])
      foe[:intro] = _INTL("Tier {1}. Let's duel!", tier[0])
    when "triad"
      foe[:level] = 7 + [n / TRIAD_DOORS, 2].min
      foe[:cards] = triad_hand(foe[:level])
    else
      foe[:trainer] = battle_trainer(type, name, n, boss)
    end
    foe
  end

  #-- Battles -------------------------------------------------------------------
  class Trainer < NPCTrainer
    attr_accessor :tower_skill
    def skill_level
      @tower_skill || super
    end
  end

  def battle_trainer(type, name, wins, boss)
    level = @run[:level]
    trainer = Trainer.new(name, type)
    trainer.tower_skill = boss ? 100 : [32 + ((wins / 7) * 12), 100].min
    trainer.lose_text = lose_line
    set = [wins / 7, 7].min
    set = [set + 2, 7].min if boss
    list = (pbGetBTPokemon("towersingle") rescue []) || []
    table = (level >= 100 ? BT_TABLE_100 : BT_TABLE_50)[set]
    tries = 0
    while trainer.party.length < TEAM_SIZE && tries < 300
      tries += 1
      pk = nil
      if list.length > 0
        lo = table[0] * list.length / 881
        hi = [table[1] * list.length / 881, list.length - 1].min
        pk = (list[lo + rand(hi - lo + 1)].createPokemon(level, BT_IVS[set], trainer) rescue nil)
      end
      pk ||= random_pokemon(level, set, trainer)
      next if !pk || trainer.party.any? { |p| p.species == pk.species }
      pk.item = nil
      pk.calc_stats
      trainer.party.push(pk)
    end
    trainer
  end

  # no Battle Tower list: any fully evolved species, stronger with the set
  def random_pokemon(level, set, trainer)
    pool = GameData::Species.keys.map { |k| GameData::Species.get(k) }.select do |s|
      s.form == 0 && s.get_evolutions(true).empty? && s.base_stats.values.sum.between?(380 + (set * 25), 540 + (set * 30))
    end
    s = pool.sample or return nil
    pk = Pokemon.new(s.id, level, trainer)
    GameData::Stat.each_main { |st| pk.iv[st.id] = BT_IVS[set] }
    pk
  end

  def fight_battle(foe)
    trainer = foe[:trainer]
    return true if trainer.party.empty?
    outcome = Battle::Outcome::UNDECIDED
    scene = BattleCreationHelperMethods.create_battle_scene
    battle = Battle.new(scene, $player.party, trainer.party, $player, trainer)
    battle.internalBattle = false   # no Bag, no Exp, no money
    BattleCreationHelperMethods.prepare_battle(battle)
    $game_temp.clear_battle_rules
    pbBattleAnimation(pbGetTrainerBattleBGM(trainer)) do
      pbSceneStandby { outcome = battle.pbStartBattle }
    end
    Input.update
    $player.party.each do |pk|
      pk.makeUnmega
      pk.makeUnprimal
    end
    won = (outcome == Battle::Outcome::WIN)
    $stats.trainer_battles_won += 1 if won
    $stats.trainer_battles_lost += 1 unless won
    won
  end

  #-- Card Duels ----------------------------------------------------------------
  def fight_cards(foe)
    pbTCGDuel(foe[:name], foe[:deck], portrait: foe[:portrait])
  end

  #-- Triple Triad --------------------------------------------------------------
  # every card with an icon, weakest to strongest (once a session)
  def triad_cards
    return @triad_cards if @triad_cards
    list = []
    GameData::Species.keys.each do |k|
      d = GameData::Species.get(k)
      next unless pbResolveBitmap(GameData::Species.icon_filename(d.species, d.form))
      t = TriadCard.new(d.id)
      list << [d.id, t.north + t.south + t.east + t.west]
    end
    @triad_cards = list.sort_by { |c| c[1] }.map(&:first)
  end

  def triad_band(level)
    cards = triad_cards
    lo, hi = TRIAD_BANDS[level] || TRIAD_BANDS[9]
    cards[(cards.length * lo).floor...[(cards.length * hi).ceil, cards.length].min] || cards
  end

  def triad_hand(level)
    band = triad_band(level)
    Array.new(5) { band.sample }
  end

  def triad_board=(b)
    @triad_board = b
  end

  def fight_triad(foe)
    @triad_board = nil
    @triad_perfect = false
    result = 3
    while result == 3   # a draw: play it again
      result = pbTriadDuel(foe[:name], 0, 0, ["noprize"], foe[:cards])
      pbMessage(_INTL("{1}: A draw? Again!", foe[:name])) if result == 3
    end
    won = (result == 1)
    @triad_perfect = won && @triad_board && @triad_board.all? { |sq| sq.owner == 1 }
    won
  end

  def triad_prize(foe)
    card = triad_band(foe[:level]).sample
    return unless card && $PokemonGlobal.triads.add(card)
    pbMessage(_INTL("A perfect game! Every square was yours.\nYou got a {1} card!", GameData::Species.get(card).name))
  end

  #-----------------------------------------------------------------------------
  # The score poster
  #-----------------------------------------------------------------------------
  def receive_board(d) = @board = d

  def fetch_board
    @board = nil
    NetworkClient.send_msg({ action: "tower_board" })
    120.times do
      Graphics.update
      Input.update
      NetworkClient.update
      break if @board
    end
    @board
  rescue StandardError
    nil
  end

  def show_board
    unless online?
      pbMessage(_INTL("Connect to the server to see the Battle Tower's boards."))
      return
    end
    b = fetch_board
    unless b
      pbMessage(_INTL("The boards couldn't be loaded. Try again in a moment."))
      return
    end
    pbFadeOutIn { BoardScreen.new(b).main }
  end

  class BoardScreen
    WHITE  = Color.new(248, 248, 248)
    GREY   = Color.new(180, 180, 200)
    GOLD   = Color.new(240, 205, 60)
    SHADOW = Color.new(40, 40, 48)
    ROWS = 5

    def initialize(data)
      @data = data
    end

    # one challenge a page (the screen's small): Left / Right turn the pages
    def main
      @vp = Viewport.new(0, 0, Graphics.width, Graphics.height)
      @vp.z = 200_000
      @sprite = BitmapSprite.new(Graphics.width, Graphics.height, @vp)
      @page = 0
      draw
      loop do
        Graphics.update
        Input.update
        break if Input.trigger?(Input::BACK) || Input.trigger?(Input::USE)
        turn = Input.repeat?(Input::RIGHT) ? 1 : Input.repeat?(Input::LEFT) ? -1 : 0
        next if turn == 0
        @page = (@page + turn) % TowerChallenge::MODE_ORDER.length
        pbPlayCursorSE
        draw
      end
      pbPlayDecisionSE
    ensure
      @sprite&.dispose
      @vp&.dispose
    end

    def ends_text
      ms = @data["ends"].to_i
      return "" if ms <= 0
      t = Time.at(ms / 1000)
      _INTL("This month ends {1} {2}", pbGetAbbrevMonthName(t.month), t.day)
    end

    # text cut down (with "...") to fit max_w pixels
    def fit(b, text, max_w)
      return text if b.text_size(text).width <= max_w
      t = text.dup
      t = t[0...-1] while t.length > 1 && b.text_size("#{t}...").width > max_w
      "#{t}..."
    end

    def draw
      b = @sprite.bitmap
      b.clear
      w = Graphics.width
      h = Graphics.height
      mode = TowerChallenge::MODE_ORDER[@page]
      pages = TowerChallenge::MODE_ORDER.length
      b.fill_rect(0, 0, w, h, Color.new(18, 14, 28))
      b.fill_rect(0, 0, w, 30, Color.new(60, 44, 20))
      b.fill_rect(0, 30, w, 2, GOLD)
      pbSetSystemFont(b)
      pbDrawTextPositions(b, [[_INTL("Battle Tower"), w / 2, 4, :center, GOLD, SHADOW]])
      pbSetSmallFont(b)
      texts = []
      texts << [TowerChallenge.mode_name(mode), 8, 38, :left, GOLD, SHADOW]
      texts << [_INTL("< {1}/{2} >", @page + 1, pages), w - 8, 38, :right, GREY, SHADOW]
      b.fill_rect(4, 58, w - 8, (ROWS * 24) + 6, Color.new(40, 34, 58))
      rows = (@data.dig("boards", mode) || [])[0, ROWS]
      texts << [_INTL("Nobody yet this month"), 14, 64, :left, GREY, SHADOW] if rows.empty?
      rows.each_with_index do |r, j|
        ry = 62 + (j * 24)
        wins = r["wins"].to_i
        f, d = TowerChallenge.place(wins)
        place = _INTL("Fl.{1} Door {2} ({3})", f, d, wins)
        name_w = w - 28 - b.text_size(place).width - 12
        texts << [fit(b, "#{j + 1}. #{r['name']}", name_w), 12, ry, :left, (j < 3 ? WHITE : GREY), SHADOW]
        texts << [place, w - 12, ry, :right, WHITE, SHADOW]
      end
      rec = @data.dig("records", mode)
      best = rec ? _INTL("Best ever: {1} ({2} wins)", rec["name"], rec["wins"].to_i) : _INTL("Best ever: nobody yet")
      texts << [fit(b, best, w - 16), 8, 196, :left, GREY, SHADOW]
      prizes = (@data["prizes"] || [50, 25, 10]).join(" / ")
      texts << [ends_text, w / 2, h - 46, :center, GREY, SHADOW] unless ends_text.empty?
      texts << [_INTL("Top 3 win {1} tokens", prizes), w / 2, h - 24, :center, GREY, SHADOW]
      pbDrawTextPositions(b, texts)
    end
  end
end

NetworkClient.on("tower_board") { |d| TowerChallenge.receive_board(d) } if defined?(NetworkClient)

# moveto doesn't end a step that's going on: after a transfer the player would
# slide from the old map's spot to the new one. On a run, a move puts them
# there for good.
class Game_Player
  alias _battle_tower_moveto moveto unless method_defined?(:_battle_tower_moveto)
  def moveto(x, y)
    _battle_tower_moveto(x, y)
    return unless TowerChallenge.active?
    @move_timer = nil
    @move_initial_x = @x
    @move_initial_y = @y
    @bumping = false
    @real_x = @x * Game_Map::REAL_RES_X
    @real_y = @y * Game_Map::REAL_RES_Y
    center(@x, @y)
  end
end

# the Triad board, to tell a perfect game
class TriadScreen
  alias _battle_tower_pbStartScreen pbStartScreen unless method_defined?(:_battle_tower_pbStartScreen)
  def pbStartScreen(*args)
    ret = _battle_tower_pbStartScreen(*args)
    TowerChallenge.triad_board = @board
    ret
  end
end

# no saving in the tower
module Game
  class << self
    alias _battle_tower_save save unless method_defined?(:_battle_tower_save)
    def save(*args, **kw)
      return false if TowerChallenge.active?
      _battle_tower_save(*args, **kw)
    end
  end
end

alias _battle_tower_pbCanAutosave? pbCanAutosave? unless defined?(_battle_tower_pbCanAutosave?)
def pbCanAutosave?
  return false if TowerChallenge.active?
  _battle_tower_pbCanAutosave?
end

# the attendant at her desk while she's up the tower with you; out of the
# tower (anything that moves you elsewhere): the run's over
EventHandlers.add(:on_enter_map, :battle_tower,
  proc { |_old_map_id|
    next unless TowerChallenge.active?
    if !TowerChallenge::MAPS.include?($game_map.map_id)
      TowerChallenge.finish
    elsif $game_map.map_id == TowerChallenge::LOBBY
      TowerChallenge.event_named(TowerChallenge::GIRL)&.erase
    end
  }
)

#-------------------------------------------------------------------------------
# Event script calls
#-------------------------------------------------------------------------------
def pbBattleTowerDesk;        TowerChallenge.desk(TowerChallenge.event_named(TowerChallenge::GIRL)); end
def pbBattleTowerBoard;       TowerChallenge.show_board;   end
def pbBattleTowerLobbyDoor;   TowerChallenge.lobby_door;   end
def pbBattleTowerLobbyArrive; TowerChallenge.lobby_arrive; end
def pbBattleTowerLiftRide;    TowerChallenge.lift_ride;    end
def pbBattleTowerLiftExit;    TowerChallenge.lift_exit;    end
def pbBattleTowerHallArrive;  TowerChallenge.hall_arrive;  end
def pbBattleTowerHallLift;    TowerChallenge.hall_lift;    end
def pbBattleTowerDoor(n);     TowerChallenge.door(n);      end
def pbBattleTowerRoom;        TowerChallenge.room;         end
def pbBattleTowerRoomExit;    TowerChallenge.room_exit;    end
