#===============================================================================
# A special catch is saved right away: a blood boss, Shadow Lugia, an Ultra
# Beast (any of the boss battles, Battle::...Encounter with boss_caught), or
# any Legendary / Mythical Pokémon (world bosses, mythical spawns, roamers).
#
# The catch only marks the save as due; the game saves once the battle is over
# and the player is back on the map with nothing running (no event, message or
# menu). An event that started the battle (a legendary's event) finishes first,
# so its switches go into the save too and the Pokémon can't come back.
#
# The blood bosses' catch (pbRecordAndStoreCaughtPokemon in 001_BloodMewtwo.rb)
# only calls this one when the server said the catch was theirs.
#===============================================================================
class Game_Temp
  attr_accessor :save_after_catch
end

module SaveAfterCatch
  def self.special?(battle, pkmn)
    return true if battle.respond_to?(:boss_caught)
    flags = (GameData::Species.get(pkmn.species).flags rescue []) || []
    flags.include?("Legendary") || flags.include?("Mythical")
  end

  def self.ready?
    return false unless $game_temp && $game_temp.save_after_catch
    return false if $game_temp.in_battle || $game_temp.in_menu || $game_temp.message_window_showing
    return false if $game_system && $game_system.map_interpreter.running?
    return false if $game_player && ($game_player.moving? || $game_player.move_route_forcing)
    true
  end

  def self.save_now
    $game_temp.save_after_catch = false
    ok = Game.save(safe: true) if defined?(Game) && Game.respond_to?(:save)
    echoln("[SaveAfterCatch] #{ok ? 'saved' : "couldn't save"}")
  rescue StandardError => e
    echoln("[SaveAfterCatch] #{e.message}")
  end
end

module SaveAfterCatchBattle
  def pbRecordAndStoreCaughtPokemon
    special = @caughtPokemon.any? { |pkmn| SaveAfterCatch.special?(self, pkmn) }
    super
    $game_temp.save_after_catch = true if special && $game_temp
  end
end
Battle.prepend(SaveAfterCatchBattle)

EventHandlers.add(:on_frame_update, :save_after_catch,
  proc {
    SaveAfterCatch.save_now if SaveAfterCatch.ready?
  }
)
