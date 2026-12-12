#===============================================================================
# Shops won't sell to outlaws either (like the nurses, 006_NoHealing.rb):
# anyone with a bounty gets turned away at the counter. Every Poké Mart and
# department store counter calls pbPokemonMart, so this wraps it. Ghost Town
# (map 510) doesn't care who you are: it's the one safe place.
#===============================================================================
module Outlaw
  SHOP_SAFE_MAPS = [510]

  class << self
    def refused_shopping?
      online? && bounty > 0 && !($game_map && SHOP_SAFE_MAPS.include?($game_map.map_id))
    end

    def shop_refusal
      pbMessage(_INTL("Sorry, we can't sell anything to someone with a bounty on their head."))
      pbMessage(_INTL("Pay your fine from the Wanted menu first, then come back."))
      OutlawHunters.report_here rescue nil   # and the clerk calls it in
    end
  end
end

alias outlaw_pbPokemonMart pbPokemonMart unless defined?(outlaw_pbPokemonMart)

def pbPokemonMart(stock, speech = nil, cantsell = false)
  return Outlaw.shop_refusal if Outlaw.refused_shopping?
  outlaw_pbPokemonMart(stock, speech, cantsell)
end
