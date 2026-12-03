#===============================================================================
# The only way to get the Exp. All: knock out a "true" Ditto.
#
# An overworld Ditto wears a random Gen 1-3 Pokémon's look (the Ditto
# Transform add-on in 022_Plugins/006_Overworld_encounters/001_Main_Part).
# Very rarely (about 1 in 387 Ditto spawns) the look it rolls is Ditto's own:
# that one is a true Ditto. Knocking it out (a win in battle, or Auto Battle's
# follower beating it; catching it doesn't count) gives the Exp. All, once
# per save (not if the bag has it already, on or off).
#===============================================================================
module DittoExpAll
  @rolled_self = false   # the look just rolled for a Ditto was Ditto

  class << self
    attr_accessor :rolled_self, :in_fight
  end

  module_function

  def has_it?
    $bag.has?(:EXPALL) || $bag.has?(:EXPALLOFF) || $player.has_exp_all
  end

  # some of these foes were knocked out: a true Ditto among them?
  def defeated(foes)
    return unless $PokemonGlobal && $bag
    return unless Array(foes).any? { |p| p.respond_to?(:true_ditto) && p.true_ditto }
    return if has_it? || $PokemonGlobal.ditto_expall_pending
    $PokemonGlobal.ditto_expall_pending = true
  end

  def free?
    $scene.is_a?(Scene_Map) && !$game_temp.in_menu && !$game_temp.in_battle &&
      !$game_temp.message_window_showing && !$game_temp.player_transferring &&
      !pbMapInterpreterRunning? && !$game_player.move_route_forcing
  end

  def give
    $PokemonGlobal.ditto_expall_pending = false
    return if has_it?
    pbMessage(_INTL("Where the Ditto fell, something is glowing...\\1"))
    pbMessage(_INTL("It wasn't pretending to be anything at all. A true Ditto!\\1"))
    pbReceiveItem(:EXPALL)
    pbMessage(_INTL("The legendary Exp. All! Every Pokémon in your party will now gain Exp. from battles."))
  end
end

class Pokemon
  attr_accessor :true_ditto   # an overworld Ditto that looked like itself
end

class PokemonGlobalMetadata
  attr_accessor :ditto_expall_pending   # earned, shown once the player's free
end

# the Ditto add-on rolled its look: was it Ditto's own?
alias ditto_expall_ow_sprite_filename ow_sprite_filename
def ow_sprite_filename(x, y, species, *args)
  ret = ditto_expall_ow_sprite_filename(x, y, species, *args)
  if species.to_s.upcase == "DITTO"
    look = VisibleEncounterSettings::LAST_TRANSFORM[:DITTO] rescue nil
    DittoExpAll.rolled_self = (look.to_s.upcase == "DITTO")
  end
  ret
end

module DittoExpAllSpawnTag
  def spawnPokeEvent(x, y, pokemon)
    DittoExpAll.rolled_self = false
    ret = super
    pokemon.true_ditto = true if DittoExpAll.rolled_self && pokemon.is_a?(Pokemon) && pokemon.species == :DITTO
    DittoExpAll.rolled_self = false
    ret
  end
end
Game_Map.prepend(DittoExpAllSpawnTag)

# a wild battle with a true Ditto in it, then won
module DittoExpAllBattle
  def initialize(scene, p1, p2, player, opponent)
    super
    DittoExpAll.in_fight = nil
    return if opponent
    foes = Array(p2).compact.select { |p| p.is_a?(Pokemon) && p.true_ditto }
    DittoExpAll.in_fight = foes if foes.any?
  end
end
Battle.prepend(DittoExpAllBattle)

EventHandlers.add(:on_wild_battle_end, :ditto_expall,
  proc { |_species, _level, decision|
    foes = DittoExpAll.in_fight
    DittoExpAll.in_fight = nil
    DittoExpAll.defeated(foes) if foes && decision == 1
  }
)

EventHandlers.add(:on_frame_update, :ditto_expall,
  proc {
    next unless $PokemonGlobal&.ditto_expall_pending && DittoExpAll.free?
    DittoExpAll.give
  }
)
