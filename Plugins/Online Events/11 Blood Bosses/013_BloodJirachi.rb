#===============================================================================
# Blood Jirachi (server: handlers/blood_jirachi.js)
#
# Wakes on a Sunday between 1 and 2 PM (server time) when someone is on Mt.
# Silver ("Magic is happening in Route ##"). Everyone sees him; he just flies
# around the routes and towns (011_BloodRotomHoOh.rb's BloodWanderer). On his
# map, a wild Pokemon in the grass can be any non-legendary
# (BLOOD_JIRACHI_GRASS_CHANCE).
#
# The battle: nothing the player does hurts him; every move he uses costs him
# 1/20 of his HP (shared by everyone). No items but Blood Balls in his battle,
# and only a Blood Ball catches him.
#
# Caught, he grants BLOOD_JIRACHI_WISHES wishes ("Wish" in the party menu):
#   Blood Boss     wake a blood boss on the server (the asleep ones; online)
#   HM             use a field move right now (Cut, Fly, Surf, Strength / Rock
#                  Smash, Flash, Whirlpool, Waterfall, Dive: the HM tools' code)
#   Ball           a Poke Ball of any kind (Blood Ball and Master Ball first)
#   Egg            an Egg of a random Pokemon
#   Server Tokens  10-75 Server Tokens (online)
#   Money/Coins    $100,000 and 1,000 Coins
#   New Skin       a wardrobe character the player doesn't have yet (not the
#                  staff ones: BLOOD_JIRACHI_NO_SKINS)
#   TM             pick its number (up/down), get that TM
#   Card           BLOOD_JIRACHI_CARDS random TCG cards, each a holo in one of
#                  the top BLOOD_JIRACHI_CARD_TIERS tiers, PSA 10 (appraised)
#   Ribbon         the Wish Upon a Star ribbon first, then a random ribbon the
#                  player doesn't have (the chat's ribbons; online)
#   Item           a random item they have none of (not Key Items); with
#                  every one, one of each Exp. Candy
#   Glitch Hurt    the glitch boss out now (MissingNo. and the other
#                  creepypasta bosses) down to 10,000 HP (online)
#   Shiny          the next Mythical / legendary boss to appear is shiny (online)
# A wish that doesn't happen (cancelled, can't be used here, offline...) isn't
# used up. After the last one he's gone, and the chat hears who used it.
#===============================================================================
BLOOD_JIRACHI_SPECIES      = :BLOODJIRACHI
BLOOD_JIRACHI_MOVES        = [:IRONHEAD, :PSYCHIC, :DAZZLINGGLEAM, :CALMMIND]
BLOOD_JIRACHI_MOVE_SPEED   = 3      # 0.25 s a tile: must match msPerTile (250) in blood_jirachi.js
BLOOD_JIRACHI_GRASS_CHANCE = 50     # % of grass encounters on his map that become a random non-legendary
BLOOD_JIRACHI_WISHES       = 3
BLOOD_JIRACHI_BALLS        = { BLOODBALL: 1, MASTERBALL: 1 }   # how many a Ball wish gives (others: 10)
BLOOD_JIRACHI_MONEY        = 100_000
BLOOD_JIRACHI_COINS        = 1_000
BLOOD_JIRACHI_NO_SKINS     = [314, 315]   # Ghost Admin, Ghost Mod: never wished for
BLOOD_JIRACHI_CARDS        = 10
BLOOD_JIRACHI_CARD_TIERS   = 4            # the rarest holo tiers a Card wish picks from
BLOOD_JIRACHI_EXP_CANDIES  = [:EXPCANDYXS, :EXPCANDYS, :EXPCANDYM, :EXPCANDYL, :EXPCANDYXL]
# HM wish: [the move's name, the HM tool item whose code does it] (010_Item_HMTools.rb)
BLOOD_JIRACHI_HMS = [
  [:CUT, :MACHETTE], [:FLY, :WINGSUIT], [:SURF, :SURFBOARD], [:STRENGTH, :GAUNTLETS],
  [:ROCKSMASH, :GAUNTLETS], [:FLASH, :FLASHLIGHT], [:WHIRLPOOL, :FLOATIES], [:WATERFALL, :UMBRELLA],
  [:DIVE, :HEAVYROCK]
]

#===============================================================================
# The battle: only his own moves hurt him; no items but Blood Balls
#===============================================================================
class Battle::BloodJirachiEncounter < Battle::BloodMewtwoEncounter
  def net; "blood_jirachi"; end
  def weaknesses; []; end
  def weakness_divisor; 20; end
  def blocks_items?; true; end
  def item_block_text; _INTL("{1}'s wish won't let you use items here!", @boss_name); end
  def defeat_text(by); _INTL("{1} wore {2} out!", by, @boss_name); end
  def elsewhere_text; _INTL("{1} has worn itself out elsewhere too!", @boss_name); end

  # a move he used costs him a chunk of his HP
  def jirachi_drain(boss)
    old = blood_weak_window
    self.blood_weak_window = :effect
    begin
      boss.pbReduceHP(weakness_chunk(boss))
    ensure
      self.blood_weak_window = old
    end
    pbDisplay(_INTL("{1}'s power drained away with the move!", boss.pbThis))
    boss.pbFaint if boss.fainted?
  end
end

class Battle::Battler
  alias _blood_jirachi_pbReducePP pbReducePP unless method_defined?(:_blood_jirachi_pbReducePP)
  def pbReducePP(move)
    ret = _blood_jirachi_pbReducePP(move)
    @blood_jirachi_moved = true if ret && @battle.is_a?(Battle::BloodJirachiEncounter) && @battle.boss_battler?(self)
    ret
  end

  alias _blood_jirachi_pbUseMove pbUseMove unless method_defined?(:_blood_jirachi_pbUseMove)
  def pbUseMove(choice, specialUsage = false)
    @blood_jirachi_moved = false
    _blood_jirachi_pbUseMove(choice, specialUsage)
  ensure
    if @blood_jirachi_moved && @battle.is_a?(Battle::BloodJirachiEncounter) && !fainted? && !@battle.decided?
      @blood_jirachi_moved = false
      @battle.jirachi_drain(self)
    end
  end
end

class << ItemHandlers
  alias _blood_jirachi_triggerCanUseInBattle triggerCanUseInBattle unless method_defined?(:_blood_jirachi_triggerCanUseInBattle)
  def triggerCanUseInBattle(item, pkmn, battler, move, firstAction, battle, scene, showMessages = true)
    if battle.respond_to?(:blocks_items?) && battle.blocks_items? && item != BLOOD_MEWTWO_BALL
      scene.pbDisplay(battle.item_block_text) if showMessages
      return false
    end
    _blood_jirachi_triggerCanUseInBattle(item, pkmn, battler, move, firstAction, battle, scene, showMessages)
  end
end

BloodJirachi = BloodWanderer.new("blood_jirachi", BLOOD_JIRACHI_SPECIES, "Blood Jirachi", BLOOD_JIRACHI_MOVES,
                                 BLOOD_JIRACHI_MOVE_SPEED, ["Followers/BLOODJIRACHI", "Followers/JIRACHI"],
                                 Battle::BloodJirachiEncounter)

# him on the map (drawn, moved, and a battle when you step on his tile)
EventHandlers.add(:on_enter_map, :blood_jirachi, proc { |_old_map_id| BloodJirachi.destroy_sprite })
EventHandlers.add(:on_frame_update, :blood_jirachi, proc { BloodJirachi.tick })

#===============================================================================
# His map: any non-legendary in the grass
#===============================================================================
module BloodJirachiMagic
  # the real Pokemon (up to Pecharunt), first forms, no custom ones
  def self.real_species
    @real ||= begin
      list = []
      GameData::Species.each_species do |sp|
        list << sp unless sp.id.to_s.start_with?("BLOOD")
        break if sp.id == :PECHARUNT
      end
      list
    end
  end

  def self.non_legendary
    @non_legendary ||= real_species.reject { |sp| %w[Legendary Mythical UltraBeast].any? { |f| sp.has_flag?(f) } }.map(&:id)
  end

  def self.grass?
    type = $game_temp.encounter_type
    type && GameData::EncounterType.exists?(type) && GameData::EncounterType.get(type).type == :land
  end
end

EventHandlers.add(:on_wild_species_chosen, :blood_jirachi_magic, proc { |encounter|
  next unless encounter.is_a?(Array) && BloodJirachi.here? && BloodJirachiMagic.grass?
  next unless rand(100) < BLOOD_JIRACHI_GRASS_CHANCE
  pool = BloodJirachiMagic.non_legendary
  encounter[0] = pool.sample unless pool.empty?
})

#===============================================================================
# The wishes
#===============================================================================
class Pokemon
  attr_writer :blood_wishes
  def blood_wishes; @blood_wishes.nil? ? BLOOD_JIRACHI_WISHES : @blood_wishes; end
end

module BloodWish
  @pending_hm = nil   # [Pokemon, tool item]: an HM wish, used once the menus are closed

  class << self
    attr_accessor :pending_hm

    def online?; BloodMewtwo.online?; end

    # a server request; its answer (nil: none)
    def ask(msg, reply)
      result = nil
      cb = NetworkClient.on(reply) { |d| result = d }
      NetworkClient.send_msg(msg)
      200.times { Graphics.update; Input.update; NetworkClient.update; break if result }
      NetworkClient.remove(reply, cb)
      result
    end

    # the party menu's Wish: true if one was made
    def menu(screen, pkmn)
      left = pkmn.blood_wishes
      if left <= 1 && $player.party.count { |p| p && !p.egg? } <= 1
        screen.pbDisplay(_INTL("{1} won't leave you alone with no one by your side.\nPut another Pokémon in your party first.", pkmn.name))
        return false
      end
      cmds = [_INTL("Blood Boss"), _INTL("HM"), _INTL("Ball"), _INTL("Egg"), _INTL("Server Tokens"),
              _INTL("Money/Coins"), _INTL("New Skin"), _INTL("TM"), _INTL("Card"), _INTL("Ribbon"),
              _INTL("Item"), _INTL("Glitch Hurt"), _INTL("Shiny"), _INTL("Weather"), _INTL("Cancel")]
      choice = screen.scene.pbShowCommands(_INTL("{1} can grant {2} more wish(es).", pkmn.name, left), cmds)
      done = case choice
             when 0 then wish_boss(screen)
             when 1 then return wish_hm(screen, pkmn)
             when 2 then wish_ball(screen)
             when 3 then wish_egg(screen)
             when 4 then wish_tokens(screen)
             when 5 then wish_money(screen)
             when 6 then wish_skin(screen)
             when 7 then wish_tm(screen)
             when 8 then wish_cards(screen)
             when 9 then wish_server(screen, "ribbon")
             when 10 then wish_item(screen)
             when 11 then wish_server(screen, "glitch")
             when 12 then wish_server(screen, "shiny")
             when 13 then wish_weather(screen)
             else false
             end
      used(pkmn, screen) if done
      done
    end

    def wish_boss(screen)
      return need_online(screen) unless online?
      d = ask({ action: "blood_jirachi_wish_list" }, "blood_jirachi_wish_list")
      return no_answer(screen) unless d
      bosses = d["bosses"] || []
      if bosses.empty?
        screen.pbDisplay(_INTL("Every blood boss is already awake!"))
        return false
      end
      cmds = bosses.map { |b| b["name"] } + [_INTL("Cancel")]
      i = screen.scene.pbShowCommands(_INTL("Wake which blood boss?"), cmds)
      return false if i < 0 || i >= bosses.length
      r = ask({ action: "blood_jirachi_wish_boss", key: bosses[i]["key"] }, "blood_jirachi_wish_result")
      return no_answer(screen) unless r
      unless r["ok"]
        screen.pbDisplay(r["text"] || _INTL("{1} is already awake.", bosses[i]["name"]))
        return false
      end
      screen.pbDisplay(_INTL("The wish was granted...\n{1} has awoken!", bosses[i]["name"]))
      true
    end

    # an HM: the menus close first, then it's tried (pbUseHiddenMove below)
    def wish_hm(screen, pkmn)
      hms = BLOOD_JIRACHI_HMS.select { |m, tool| GameData::Move.exists?(m) && ItemHandlers::UseInField[tool] }
      cmds = hms.map { |m, _| GameData::Move.get(m).name } + [_INTL("Cancel")]
      i = screen.scene.pbShowCommands(_INTL("Use which move?"), cmds)
      return false if i < 0 || i >= hms.length
      @pending_hm = [pkmn, hms[i][1]]
      screen.scene.pbEndScene
      throw :blood_wish_hm
    end

    def run_hm
      pkmn, tool = @pending_hm
      @pending_hm = nil
      return unless pkmn && tool
      return unless ItemHandlers.triggerUseFromBag(tool) == 2
      return unless ItemHandlers.triggerUseInField(tool) > 0
      used(pkmn)
    end

    def wish_ball(screen)
      first = BLOOD_JIRACHI_BALLS.keys.select { |b| GameData::Item.exists?(b) }
      rest = []
      GameData::Item.each { |it| rest << it.id if it.is_poke_ball? && !first.include?(it.id) }
      rest.sort_by! { |b| GameData::Item.get(b).name }
      balls = first + rest
      cmds = balls.map { |b| GameData::Item.get(b).name } + [_INTL("Cancel")]
      i = screen.scene.pbShowCommands(_INTL("Wish for which Ball?"), cmds)
      return false if i < 0 || i >= balls.length
      qty = BLOOD_JIRACHI_BALLS[balls[i]] || 10
      unless $bag.add(balls[i], qty)
        screen.pbDisplay(_INTL("There's no room in the Bag."))
        return false
      end
      item = GameData::Item.get(balls[i])
      screen.pbDisplay(_INTL("The wish was granted...\nYou got {1}x {2}!", qty, qty > 1 ? item.name_plural : item.name))
      true
    end

    def wish_egg(screen)
      if $player.party_full?
        screen.pbDisplay(_INTL("Your party is full. Make room for the Egg first."))
        return false
      end
      sp = BloodJirachiMagic.real_species.sample
      return false unless sp && pbGenerateEgg(sp.id, _INTL("A wish on Blood Jirachi"))
      screen.pbHardRefresh if screen.respond_to?(:pbHardRefresh)
      screen.pbDisplay(_INTL("The wish was granted...\nAn Egg appeared in your party!"))
      true
    end

    def wish_tokens(screen)
      return need_online(screen) unless online?
      r = ask({ action: "blood_jirachi_wish_tokens" }, "blood_jirachi_wish_result")
      return no_answer(screen) unless r
      unless r["ok"]
        screen.pbDisplay(r["text"] || _INTL("The wish couldn't be granted."))
        return false
      end
      screen.pbDisplay(_INTL("The wish was granted...\nYou got {1} Server Tokens!", r["tokens"].to_i))
      true
    end

    def wish_money(screen)
      $player.money += BLOOD_JIRACHI_MONEY
      $player.coins += BLOOD_JIRACHI_COINS
      screen.pbDisplay(_INTL("The wish was granted...\nYou got ${1} and {2} Coins!",
                             BLOOD_JIRACHI_MONEY.to_s_formatted, BLOOD_JIRACHI_COINS.to_s_formatted))
      true
    end

    def wish_skin(screen)
      locked = []
      GameData::PlayerMetadata.each do |meta|
        next if PlayerUnlocks.unlocked?(meta.id) || BLOOD_JIRACHI_NO_SKINS.include?(meta.id)
        locked << meta
      end
      if locked.empty?
        screen.pbDisplay(_INTL("You already have every skin!"))
        return false
      end
      meta = locked.sample
      PlayerUnlocks.unlock(meta.id)
      name = GameData::TrainerType.exists?(meta.trainer_type) ? GameData::TrainerType.get(meta.trainer_type).name : meta.id.to_s
      screen.pbDisplay(_INTL("The wish was granted...
✨ {1} has been added to your wardrobe!", name))
      true
    end

    # TM: its number, chosen up/down
    def tm_id(n); n < 100 ? :"TM#{format('%02d', n)}" : :"TM#{n}"; end

    def wish_tm(screen)
      top = 1
      top += 1 while GameData::Item.exists?(tm_id(top + 1))
      n = screen.scene.pbChooseNumber(_INTL("Which TM? (1-{1})", top), top, 1)
      return false if n.nil? || n <= 0
      id = tm_id(n)
      return false unless GameData::Item.exists?(id)
      item = GameData::Item.get(id)
      move = item.move ? GameData::Move.get(item.move).name : ""
      return false unless screen.pbConfirm(_INTL("Wish for {1} {2}?", item.name, move))
      unless $bag.add(id)
        screen.pbDisplay(_INTL("There's no room in the Bag."))
        return false
      end
      screen.pbDisplay(_INTL("The wish was granted...\nYou got {1} {2}!", item.name, move))
      true
    end

    # Card: random cards, each a holo in one of the rarest tiers, PSA 10
    def wish_cards(screen)
      return false unless defined?(TCG) && defined?(TCG::HOLO_TIERS)
      tiers = TCG::HOLO_TIERS.last(BLOOD_JIRACHI_CARD_TIERS).map(&:first)
      pool = TCG::CARD_ORDER.reject { |id| TCG::CARDS[id][:type].to_s.start_with?("TYPE_ENERGY") }
      got = []
      BLOOD_JIRACHI_CARDS.times do
        hid = TCG.holo_id(pool.sample, tiers.sample) or next
        TCG.add_card(hid)
        list = TCG::Grades.store[hid.to_sym]
        list[-1] = [10, 0, true] if list && !list.empty?   # (the copy just added: PSA 10, appraised)
        got << _INTL("{1} ({2})", TCG.card_name(TCG.base_id(hid)), TCG.holo_name(TCG.holo_tier(hid)))
      end
      return false if got.empty?
      pbMEPlay("Item get") rescue nil
      screen.pbDisplay(_INTL("The wish was granted...\n{1} PSA 10 holo cards!", got.length))
      got.each_slice(3) { |part| screen.pbDisplay(part.join("\n")) }
      true
    end

    # Item: a random one they have none of
    def wish_item(screen)
      pool = []
      GameData::Item.each do |it|
        next if it.is_key_item? || $bag.has?(it.id)
        next if it.id.to_s.start_with?("BLOOD")   # (the blood bosses' own things)
        pool << it.id
      end
      if pool.empty?
        candies = BLOOD_JIRACHI_EXP_CANDIES.select { |c| GameData::Item.exists?(c) }
        candies.each { |c| $bag.add(c) }
        screen.pbDisplay(_INTL("You already have one of everything!\nThe wish brought one of each Exp. Candy instead."))
        return true
      end
      id = pool.sample
      unless $bag.add(id)
        screen.pbDisplay(_INTL("There's no room in the Bag."))
        return false
      end
      screen.pbDisplay(_INTL("The wish was granted...\nYou got {1}!", GameData::Item.get(id).name))
      true
    end

    # Ribbon / Glitch Hurt / Shiny: the server grants them
    def wish_server(screen, kind)
      return need_online(screen) unless online?
      r = ask({ action: "blood_jirachi_wish_extra", kind: kind }, "blood_jirachi_wish_result")
      return no_answer(screen) unless r
      unless r["ok"]
        screen.pbDisplay(r["text"] || _INTL("The wish couldn't be granted."))
        return false
      end
      screen.pbDisplay(_INTL("The wish was granted...\n{1}", r["text"]))
      true
    end

    # Weather: the server's weather event (place, weather, rare Pokémon) for
    # everyone (server weekly_weather.js wish; choices from its packet)
    def wish_weather(screen)
      return need_online(screen) unless online?
      opts = defined?(WeeklyWeather) && WeeklyWeather.data && WeeklyWeather.data["wish_options"]
      unless opts.is_a?(Hash)
        NetworkClient.send_msg({ action: "weekly_weather_hello" })
        30.times { Graphics.update; Input.update; NetworkClient.update }
        opts = WeeklyWeather.data && WeeklyWeather.data["wish_options"] if defined?(WeeklyWeather)
      end
      return no_answer(screen) unless opts.is_a?(Hash)
      places   = opts["places"] || []
      weathers = opts["weathers"] || []
      sets     = opts["spawns"] || []
      return no_answer(screen) if places.empty? || weathers.empty? || sets.empty?
      p = screen.scene.pbShowCommands(_INTL("Where should the weather go?"), places.map { |x| x["name"].to_s } + [_INTL("Cancel")])
      return false if p < 0 || p >= places.length
      w = screen.scene.pbShowCommands(_INTL("What weather?"), weathers.map { |x| x["name"].to_s } + [_INTL("Cancel")])
      return false if w < 0 || w >= weathers.length
      labels = sets.map do |s|
        (s["species"] || []).first(3).map { |sp|
          GameData::Species.exists?(sp.to_s.to_sym) ? GameData::Species.get(sp.to_s.to_sym).name : sp.to_s.capitalize
        }.join(", ") + "..."
      end
      s = screen.scene.pbShowCommands(_INTL("Which Pokémon should come with it?"), labels + [_INTL("Cancel")])
      return false if s < 0 || s >= sets.length
      return false unless screen.pbConfirm(_INTL("Wish for {1} over {2}?\nIt changes the weather for everyone!",
                                                 weathers[w]["name"], places[p]["name"]))
      r = ask({ action: "blood_jirachi_wish_extra", kind: "weather", place: places[p]["key"],
                weather: weathers[w]["key"], spawns: sets[s]["key"] }, "blood_jirachi_wish_result")
      return no_answer(screen) unless r
      unless r["ok"]
        screen.pbDisplay(r["text"] || _INTL("The wish couldn't be granted."))
        return false
      end
      screen.pbDisplay(_INTL("The wish was granted...\n{1}", r["text"]))
      true
    end

    def need_online(screen)
      screen.pbDisplay(_INTL("That wish needs you to be online."))
      false
    end

    def no_answer(screen)
      screen.pbDisplay(_INTL("The wish couldn't reach the server. Try again in a moment."))
      false
    end

    # a wish was made: one fewer; the last one and he's gone. Then the game
    # saves at once, so quitting without saving can't bring a wish back (and
    # the save's count stays in step with the server's, blood_jirachi.js)
    def used(pkmn, screen = nil)
      pkmn.blood_wishes = pkmn.blood_wishes - 1
      if pkmn.blood_wishes <= 0
        text = _INTL("That was {1}'s last wish...\nIt scattered into stardust and was gone.", pkmn.name)
        screen ? screen.pbDisplay(text) : pbMessage(text)
        idx = $player.party.index(pkmn)
        $player.party.delete_at(idx) if idx
        NetworkClient.send_msg({ action: "blood_jirachi_last_wish" }) if online?
        screen.pbHardRefresh if screen && screen.respond_to?(:pbHardRefresh)
      end
      quick_save
    end

    def quick_save
      ok = Game.save(safe: true) if defined?(Game) && Game.respond_to?(:save)
      echoln("[BloodWish] #{ok ? 'saved' : "couldn't save"}")
    rescue StandardError => e
      echoln("[BloodWish] save: #{e.message}")
    end
  end
end

MenuHandlers.add(:party_menu, :blood_wish, {
  "name"      => _INTL("Wish"),
  "order"     => 15,
  "condition" => proc { |screen, party, party_idx|
    pkmn = party[party_idx]
    next pkmn && !pkmn.egg? && pkmn.isSpecies?(BLOOD_JIRACHI_SPECIES) && pkmn.blood_wishes > 0
  },
  "effect"    => proc { |screen, party, party_idx| BloodWish.menu(screen, party[party_idx]) }
})

# An HM wish closes the party screen (like a field move) and is tried once the
# pause menu is gone
# (prepended, not aliased: Legendary Ride prepends its own pbPokemonScreen,
# and an alias of a prepended method calls itself forever)
module BloodWishPartyScreen
  def pbPokemonScreen
    ret = nil
    caught = true
    catch(:blood_wish_hm) do
      ret = super
      caught = false
    end
    return ret unless caught
    BloodWish.pending_hm ? [BloodWish.pending_hm[0], :BLOOD_WISH_HM] : nil
  end
end
PokemonPartyScreen.prepend(BloodWishPartyScreen)

alias _blood_wish_pbUseHiddenMove pbUseHiddenMove unless defined?(_blood_wish_pbUseHiddenMove)
def pbUseHiddenMove(pokemon, move)
  return BloodWish.run_hm if move == :BLOOD_WISH_HM
  _blood_wish_pbUseHiddenMove(pokemon, move)
end
