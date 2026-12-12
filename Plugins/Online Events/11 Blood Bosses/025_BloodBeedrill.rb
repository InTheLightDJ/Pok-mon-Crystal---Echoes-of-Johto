#===============================================================================
# Blood Beedrill (server: handlers/blood_beedrill.js, on blood_wanderer.js)
#
# He's released one way only: when a battle with another blood boss starts
# (pbBloodBossBattle, 001_BloodMewtwo.rb; not the blood gods), the server may
# have him join it. It's a double battle (1 vs 2 with only one Pokémon able to
# fight), and that releases him for this player (kept in the save; only players
# he's been released for see him) and wakes him. While he's awake he never
# joins another battle; beaten or caught, the next blood battle may bring him.
#
# In a battle he joined: he's a helper, not the boss. Only Fire-type moves
# hurt him: each hit takes 1/BLOOD_BEEDRILL_HELPER_FIRE_HITS of his HP, and
# nothing else touches him. No ball can be aimed while both are up (two
# Pokémon); once the boss is beaten, he flies off and the battle ends. His
# moves there are a doubles set: Rage Powder pulls attacks off the boss,
# Tailwind speeds them both up, Struggle Bug hits both of your Pokémon.
#
# Awake, he lives in the National Park (BLOOD_BEEDRILL_PARK) and hunts the
# trainers there: he flies at you, and reaching your tile starts his own fight.
# Bug-type wild Pokémon in the park are BLOOD_BEEDRILL_BUG_BOOST levels
# stronger while he's awake.
#
# His own fight: shared HP. Nothing hurts him but Fire-type moves: each hit
# takes 1/10 of his HP. At 0 he's beaten for everyone; only a Blood Ball can
# catch him (the first catch wins).
#
# Graphics: Graphics/Pokemon/BLOODBEEDRILL(.png, b.png), Pokemon/Icons/BLOODBEEDRILL,
#           Characters/Followers/BLOODBEEDRILL
#===============================================================================
BLOOD_BEEDRILL_SPECIES        = :BLOODBEEDRILL
BLOOD_BEEDRILL_MOVES          = [:POISONJAB, :XSCISSOR, :DRILLRUN, :SWORDSDANCE]    # his own fights
BLOOD_BEEDRILL_DOUBLE_MOVES   = [:RAGEPOWDER, :TAILWIND, :STRUGGLEBUG, :POISONJAB]  # joining another boss
BLOOD_BEEDRILL_MOVE_SPEED     = 3        # 0.25 s a tile: must match MS_PER_TILE (250) in blood_beedrill.js
BLOOD_BEEDRILL_PARK           = [233, 429, 232, 234]   # must match PARK in blood_beedrill.js
BLOOD_BEEDRILL_BUG_BOOST      = 10..30   # levels added to the park's Bug-types while he's awake
BLOOD_BEEDRILL_HELPER_FIRE_HITS = 4      # in a battle he joined: Fire hits that drive him off

BLOOD_BOSS_SPECIES << BLOOD_BEEDRILL_SPECIES unless BLOOD_BOSS_SPECIES.include?(BLOOD_BEEDRILL_SPECIES)

#===============================================================================
# His own fight
#===============================================================================
class Battle::BloodBeedrillEncounter < Battle::BloodMewtwoEncounter
  def net; "blood_beedrill"; end
  def weaknesses; [:fire_move]; end
  def wounds_text(boss); _INTL("{1} shrugs it off! Only fire drives it back!", boss.pbThis); end
  def defeat_text(by); _INTL("{1} burned {2} out of the sky!", by, @boss_name); end
  def elsewhere_text; _INTL("Someone else is burning {1} too!", @boss_name); end
end

module BloodBeedrill
  WANDERER = BloodWanderer.new("blood_beedrill", BLOOD_BEEDRILL_SPECIES, "Blood Beedrill", BLOOD_BEEDRILL_MOVES,
                               BLOOD_BEEDRILL_MOVE_SPEED, ["Followers/BLOODBEEDRILL", "Followers/BEEDRILL"],
                               Battle::BloodBeedrillEncounter, proc { BloodBoss.released?(:beedrill) })

  module_function

  def name; WANDERER.name; end
  def active?; WANDERER.active?; end
  def in_park?(map_id = $game_map&.map_id); BLOOD_BEEDRILL_PARK.include?(map_id); end

  def tick
    BloodBoss.report_release(:beedrill) if Graphics.frame_count % 60 == 0
    WANDERER.tick
  end

  # a blood battle (net) is starting: does he join it? His Pokémon at level, or nil
  def join_battle(net, level)
    return nil if net == "blood_beedrill" || !BloodMewtwo.online? || !GameData::Species.exists?(BLOOD_BEEDRILL_SPECIES)
    result = nil
    cb = NetworkClient.on("blood_beedrill_join_result") { |d| result = d }
    NetworkClient.send_msg({ action: "blood_beedrill_join", net: net })
    90.times { Graphics.update; Input.update; NetworkClient.update; break if result }
    NetworkClient.remove("blood_beedrill_join_result", cb)
    return nil unless result && result["join"]
    BloodBoss.release(:beedrill)
    pbMessage(_INTL("An angry buzzing closes in...\\nSomething soaked in blood dives into the fight!"))
    pkmn = Pokemon.new(BLOOD_BEEDRILL_SPECIES, level)
    pkmn.forget_all_moves
    BLOOD_BEEDRILL_DOUBLE_MOVES.select { |m| GameData::Move.exists?(m) }.each { |m| pkmn.learn_move(m) }
    pkmn.item = nil
    pkmn
  rescue StandardError
    nil
  end
end

NetworkClient.on("blood_beedrill_released") { |_d| BloodBoss.release(:beedrill) }

EventHandlers.add(:on_enter_map, :blood_beedrill, proc { |_old_map_id| BloodBeedrill::WANDERER.destroy_sprite })
EventHandlers.add(:on_frame_update, :blood_beedrill, proc { BloodBeedrill.tick })

# the park's Bug-types grow stronger while he's awake
EventHandlers.add(:on_wild_pokemon_created, :blood_beedrill_bugs, proc { |pkmn|
  next unless BloodBeedrill.active? && BloodBeedrill.in_park?
  next unless pkmn.types.include?(:BUG) && !BLOOD_BOSS_SPECIES.include?(pkmn.species)
  pkmn.level = [pkmn.level + rand(BLOOD_BEEDRILL_BUG_BOOST), GameData::GrowthRate.max_level].min
  pkmn.reset_moves
  pkmn.calc_stats
  pkmn.hp = pkmn.totalhp
})

#===============================================================================
# A battle he joined: he's the helper at blood_helper_index (3)
#===============================================================================
class Battle::BloodMewtwoEncounter
  attr_accessor :blood_helper_index
  attr_accessor :blood_helper_fire_hit   # a Fire hit on him is about to land (let it through)
  attr_accessor :blood_helper_shrugged   # something hit him and did nothing (for the message)

  def blood_helper?(b); !b.nil? && !@blood_helper_index.nil? && b.index == @blood_helper_index; end
  def blood_helper; @blood_helper_index ? @battlers[@blood_helper_index] : nil; end

  # the boss is beaten (or gone) and he's still up: he flies off, it's over
  alias _beedrill_pbEndOfRoundPhase pbEndOfRoundPhase unless method_defined?(:_beedrill_pbEndOfRoundPhase)
  def pbEndOfRoundPhase
    _beedrill_pbEndOfRoundPhase
    helper_flies_off
  end

  def helper_flies_off
    return if decided?
    h = blood_helper
    boss = @battlers[1]
    return unless h && !h.fainted? && (boss.nil? || boss.fainted?)
    pbDisplay(_INTL("{1} buzzed off toward the National Park!", h.pbThis))
    @decision = Battle::Outcome::WIN
  end
end

class Battle::Move
  alias _beedrill_pbReduceDamage pbReduceDamage unless method_defined?(:_beedrill_pbReduceDamage)
  def pbReduceDamage(user, target)
    _beedrill_pbReduceDamage(user, target)
    battle = @battle
    return unless battle.is_a?(Battle::BloodMewtwoEncounter) && battle.blood_helper?(target)
    ds = target.damageState
    return if ds.substitute || ds.hpLost <= 0
    if (@calcType || @type) == :FIRE
      hits = BLOOD_BEEDRILL_HELPER_FIRE_HITS
      amt = [[(target.totalhp + hits - 1) / hits, 1].max, target.hp].min
      ds.totalHPLost += amt - ds.hpLost
      ds.hpLost = amt
      battle.blood_helper_fire_hit = true
    else
      ds.totalHPLost -= ds.hpLost
      ds.hpLost = 0
      battle.blood_helper_shrugged = true
    end
  end
end

class Battle::Battler
  # nothing but a Fire hit lowers his HP (no poison, recoil, weather...)
  alias _beedrill_pbReduceHP pbReduceHP unless method_defined?(:_beedrill_pbReduceHP)
  def pbReduceHP(amt, anim = true, registerDamage = true, anyAnim = true)
    battle = @battle
    unless battle.is_a?(Battle::BloodMewtwoEncounter) && battle.blood_helper?(self) && amt > 0
      return _beedrill_pbReduceHP(amt, anim, registerDamage, anyAnim)
    end
    if battle.blood_helper_fire_hit
      battle.blood_helper_fire_hit = false
      return _beedrill_pbReduceHP(amt, anim, registerDamage, anyAnim)
    end
    0
  end

  alias _beedrill_pbUseMove pbUseMove unless method_defined?(:_beedrill_pbUseMove)
  def pbUseMove(choice, specialUsage = false)
    _beedrill_pbUseMove(choice, specialUsage)
  ensure
    battle = @battle
    if battle.is_a?(Battle::BloodMewtwoEncounter)
      battle.blood_helper_fire_hit = false
      if battle.blood_helper_shrugged
        battle.blood_helper_shrugged = false
        h = battle.blood_helper
        battle.pbDisplay(_INTL("{1} shrugs it off! Only fire drives it back!", h.pbThis)) if h && !h.fainted?
      end
    end
  end
end
