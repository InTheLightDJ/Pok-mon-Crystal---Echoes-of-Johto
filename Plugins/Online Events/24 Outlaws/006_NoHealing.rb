#===============================================================================
# Pokémon Centers won't heal outlaws: anyone with a bounty gets turned away by
# the nurse. Every nurse event starts with the script `pbSetPokemonCenter`, so
# when one starts for a wanted player it runs a short refusal instead (which
# also skips setting the Center as the place you black out to). No map edits.
#===============================================================================
module Outlaw
  class << self
    def refused_healing?
      online? && bounty > 0
    end

    def nurse_list?(list)
      return false unless list.is_a?(Array)
      list.first(3).any? do |c|
        c.code == 355 && c.parameters[0].to_s.strip.start_with?("pbSetPokemonCenter")
      end
    end

    def refusal_list
      lines = [
        _INTL("I'm sorry. Pokémon Center policy says we can't treat the Pokémon of anyone with a bounty on their head."),
        _INTL("Pay your fine from the Wanted menu, and then we'll be happy to help.")
      ]
      lines.map { |t| RPG::EventCommand.new(101, 0, [t]) } + [RPG::EventCommand.new(0, 0, [])]
    end
  end
end

class Interpreter
  alias outlaw_nurse_setup setup unless method_defined?(:outlaw_nurse_setup)

  def setup(list, event_id, map_id = nil)
    if Outlaw.refused_healing? && Outlaw.nurse_list?(list)
      list = Outlaw.refusal_list
      OutlawHunters.report_here rescue nil   # and she calls it in
    end
    outlaw_nurse_setup(list, event_id, map_id)
  end
end
