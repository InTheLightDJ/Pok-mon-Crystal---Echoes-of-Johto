#===============================================================================
# The Blood Moon (a fortune from the fortune teller: 002_FortuneTeller.rb,
# server handlers/fortune.js "bloodmoon", half as likely as the other kinds)
#
# For the rest of the player's real day (until midnight on their PC clock),
# every night (the game's night) outdoors turns slightly red, and wild
# encounters on land and in caves (step-on battles and the overworld spawns)
# can be a Blood Ursaluna instead (1 in BloodMoon::SPAWN_CHANCE). It's the
# only way Blood Ursaluna ever appears.
#
# Blood Ursaluna:
#   - only an Ursaring can hurt it ("It doesn't affect..." for everyone else;
#     no poison, burn, weather, recoil, Perish Song or the like either)
#   - its own moves are super effective against Ursaring
#   - only a Blood Ball catches it
#   - beaten: sometimes it drops a Peat Block (DROP / DROP_CHANCE)
# Graphics: Graphics/Pokemon/BLOODURSALUNA(.png, b.png),
#           Graphics/Characters/Followers/BLOODURSALUNA.png
#===============================================================================
module BloodMoon
  SPECIES      = :BLOODURSALUNA
  HUNTS        = [:URSARING]     # the only ones that can hurt it (and that it hits super effectively)
  BALL         = :BLOODBALL
  SPAWN_CHANCE = 12              # 1 in this many night encounters
  LEVEL_BONUS  = 5               # its level: the encounter's + this (up to 100)
  DROP         = :PEATBLOCK
  DROP_CHANCE  = 50              # % when beaten
  TINT         = Color.new(200, 0, 0)
  TINT_OPACITY = 46              # how red the night gets (0-255)
  FADE         = 2               # opacity per frame while fading
  Z            = 99_980          # just under Blood Darkrai's darkness

  @sprite   = nil
  @opacity  = 0
  @attacker = nil                # the battler using a move right now

  class << self
    attr_accessor :attacker

    # the fortune: the rest of today (real day)
    def fortune?
      f = Fortune.active
      !!(f && f["kind"] == "bloodmoon")
    end

    def night?
      PBDayNight.isNight?
    rescue StandardError
      false
    end

    def rising?; fortune? && night?; end

    def outdoors?
      !!($game_map && $game_map.metadata&.outdoor_map)
    end

    # the next midnight on the player's clock (Time#to_i)
    def midnight
      t = Time.now
      Time.local(t.year, t.month, t.day).to_i + 86_400
    end

    def ursaluna?(b); !!b && (b.respond_to?(:isSpecies?) ? b.isSpecies?(SPECIES) : b.species == SPECIES); end
    def ursaring?(b); !!b && HUNTS.any? { |s| b.respond_to?(:isSpecies?) ? b.isSpecies?(s) : b.species == s }; end

    #---------------------------------------------------------------------------
    # The red night
    #---------------------------------------------------------------------------
    def dispose_sprite
      @sprite.bitmap&.dispose if @sprite && !@sprite.disposed?
      @sprite&.dispose unless @sprite.nil? || @sprite.disposed?
      @sprite = nil
    end

    def make_sprite
      vp = Spriteset_Map.viewport
      return nil unless vp
      s = Sprite.new(vp)
      s.bitmap = Bitmap.new(Graphics.width, Graphics.height)
      s.bitmap.fill_rect(0, 0, Graphics.width, Graphics.height, TINT)
      s.z = Z
      s.opacity = 0
      s
    end

    def tick
      want = $scene.is_a?(Scene_Map) && rising? && outdoors? ? TINT_OPACITY : 0
      @opacity = want > @opacity ? [@opacity + FADE, want].min : [@opacity - FADE, want].max
      if @opacity <= 0
        @sprite.visible = false if @sprite && !@sprite.disposed?
        return
      end
      @sprite = nil if @sprite && (@sprite.disposed? || (@sprite.viewport&.disposed? rescue true))
      @sprite ||= make_sprite
      return unless @sprite
      @sprite.visible = true
      @sprite.opacity = @opacity
    rescue StandardError => e
      echoln("[BloodMoon] #{e.message}") if $DEBUG
    end

    #---------------------------------------------------------------------------
    # The spawns
    #---------------------------------------------------------------------------
    def land_encounter?
      t = $game_temp&.encounter_type
      return false unless t
      %i[land cave].include?(GameData::EncounterType.get(t).type)
    rescue StandardError
      false
    end

    def maybe_spawn(encounter)
      return unless encounter.is_a?(Array) && encounter[0]
      return unless rising? && land_encounter? && GameData::Species.exists?(SPECIES)
      return if $PokemonGlobal.roamEncounter || $PokemonGlobal.surfing
      return if defined?(pbInBugContest?) && pbInBugContest?
      return if rand(SPAWN_CHANCE) != 0
      encounter[0] = SPECIES
      encounter[1] = [encounter[1].to_i + LEVEL_BONUS, 100].min
    end

    def made(pkmn)
      return unless pkmn.species == SPECIES
      pkmn.shiny = false
      pkmn.reset_moves
      pkmn.calc_stats
    end
  end
end

EventHandlers.add(:on_frame_update, :blood_moon, proc { BloodMoon.tick })
EventHandlers.add(:on_enter_map, :blood_moon, proc { |_old| BloodMoon.dispose_sprite })
EventHandlers.add(:on_wild_species_chosen, :blood_moon, proc { |enc| BloodMoon.maybe_spawn(enc) })
EventHandlers.add(:on_wild_pokemon_created, :blood_moon, proc { |pkmn| BloodMoon.made(pkmn) })

# beaten (not caught, not run from): sometimes a Peat Block
EventHandlers.add(:on_wild_battle_end, :blood_moon,
  proc { |species, _level, decision|
    next unless species == BloodMoon::SPECIES && decision == 1
    next unless GameData::Item.exists?(BloodMoon::DROP) && rand(100) < BloodMoon::DROP_CHANCE
    pbMessage(_INTL("The Blood Ursaluna left something behind as it faded into the red night..."))
    pbReceiveItem(BloodMoon::DROP)
  }
)

#===============================================================================
# Its battles
#===============================================================================
module BloodMoonMove
  # only an Ursaring touches it; it hits Ursaring super effectively
  def pbCalcTypeMod(moveType, user, target)
    ret = super
    if BloodMoon.ursaluna?(target) && !BloodMoon.ursaring?(user)
      return Effectiveness::INEFFECTIVE_MULTIPLIER
    end
    if BloodMoon.ursaluna?(user) && BloodMoon.ursaring?(target) && !Effectiveness.ineffective?(ret)
      return [ret, Effectiveness::SUPER_EFFECTIVE_MULTIPLIER].max
    end
    ret
  end
end
Battle::Move.prepend(BloodMoonMove)

module BloodMoonBattler
  def pbUseMove(*args, **kw)
    old = BloodMoon.attacker
    BloodMoon.attacker = self
    super
  ensure
    BloodMoon.attacker = old
  end

  # whatever else would hurt it (Pain Split, Perish Song, its own confusion...):
  # only an Ursaring's move
  def pbReduceHP(amt, *args)
    return 0 if BloodMoon.ursaluna?(self) && !BloodMoon.ursaring?(BloodMoon.attacker)
    super
  end

  def takesIndirectDamage?(showMsg = false)
    return false if BloodMoon.ursaluna?(self)
    super
  end
end
Battle::Battler.prepend(BloodMoonBattler)

# only a Blood Ball holds it
module BloodMoonCatch
  def pbCaptureCalc(pkmn, battler, catch_rate, ball)
    return (ball == BloodMoon::BALL ? 4 : 0) if pkmn.species == BloodMoon::SPECIES
    super
  end
end
Battle.prepend(BloodMoonCatch)
Battle::Coop.prepend(BloodMoonCatch) if defined?(Battle::Coop)
