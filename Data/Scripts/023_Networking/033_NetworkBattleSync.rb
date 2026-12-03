#===============================================================================
# NetworkBattleSync — keeps a battle that two games run side by side (online
# PvP in 004_NetworkBattle.rb, team battles in 035_NetworkCoopBattle.rb)
# working out the same way on both screens.
#
# 1. Its own dice. All battle mechanics roll through Battle#pbRandom (damage
#    rolls, accuracy, crits, speed ties, secondary effects, catch shakes) and
#    the AI through Battle::AI#pbAIRandom. Both used Ruby's global rand(),
#    which the battle *animations* also draw from (Poké Ball particles, stat
#    sparkles... Battle_Scene_BaseAnimation.rb). Two screens never play quite
#    the same animations (one player has Battle Effects off, throws a
#    different ball, ...), so after a shared srand() their dice still drifted
#    apart. A network battle now has network_rng, a Random of its own seeded
#    from the server's per-turn seed, that only battle logic uses.
#    Plain rand() calls inside battle logic (Loaded Dice's hit count) and the
#    .sample in pbCalcOptimalType go through it too.
#
# 2. No obedience roll. A traded Pokémon above its trainer's badge level rolls
#    to obey — but only on its owner's screen (on the other screen it belongs
#    to an "NPC", which never rolls), so one screen used up a die the other
#    didn't, and could even have it loaf around on one screen only. Network
#    battles skip the check (a link battle, like PvP's copied parties).
#===============================================================================
class Battle
  # A Random only battle logic uses, for battles played on two screens at
  # once (nil = an ordinary battle, which uses the global rand)
  def network_rng; return nil; end

  def pbRandom(x)
    rng = network_rng
    return rng ? rng.rand(x) : rand(x)
  end

  alias __netsync__pbCalcOptimalType pbCalcOptimalType unless method_defined?(:__netsync__pbCalcOptimalType)
  def pbCalcOptimalType(user, target, move, effective_types, target_types, check_type)
    rng = network_rng
    return __netsync__pbCalcOptimalType(user, target, move, effective_types, target_types, check_type) if !rng
    return effective_types[0] if effective_types.length == 1
    target_types.each do |target_type|
      effectiveness = Hash.new { |key, value| key[value] = [] }
      effective_types.each do |type|
        strength = move.pbCalcTypeModSingle(target_type, type, user, target)
        effectiveness[strength] << type
      end
      effective_types = effectiveness.sort.first[1].clone
      break if effective_types.length == 1
    end
    return check_type if effective_types.include?(check_type)
    return effective_types.sample(random: rng)
  end
end

class Battle::Move
  private

  # Moves that call rand() directly (Loaded Dice) use the battle's dice
  def rand(*args)
    rng = @battle&.network_rng
    return rng.rand(*args) if rng && args.length == 1
    super
  end
end

class Battle::AI
  alias __netsync__pbAIRandom pbAIRandom unless method_defined?(:__netsync__pbAIRandom)
  def pbAIRandom(x)
    return @battle.pbRandom(x) if @battle.network_rng
    return __netsync__pbAIRandom(x)
  end
end

class Battle::Battler
  alias __netsync__pbObedienceCheck? pbObedienceCheck? unless method_defined?(:__netsync__pbObedienceCheck?)
  def pbObedienceCheck?(choice)
    return true if @battle.network_rng
    return __netsync__pbObedienceCheck?(choice)
  end
end

#-------------------------------------------------------------------------------
# PvP: the dice are re-made from each turn's seed (see pbCommandPhase there)
#-------------------------------------------------------------------------------
class Battle::NetworkPvP < Battle
  attr_accessor :net_rng

  def network_rng; return @net_rng; end
end
