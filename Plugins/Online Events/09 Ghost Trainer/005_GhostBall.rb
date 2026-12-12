#===============================================================================
# The Ghost Ball (PBS/items.txt GHOSTBALL; the ghosts give it to their close
# friends now and then: server handlers/ghost_shop.js freebie)
#
# Catches like a Poké Ball (no catch-rate change). When it catches a Pokémon
# that has a Shadow form, there's a GHOST_BALL_SHADOW_CHANCE % chance it turns
# Shadow (the Super Ghost Ball, SUPERGHOSTBALL = 2 Ghost Balls in the Crafting
# Box, always does it):
#   - a Shadow look: Graphics/Pokemon/<SPECIES> SHADOW.png (the Scavenger
#     Hunt's pictures; pkmn.event_look = "SHADOW", 08 Scavenger Hunt)
#   - or a Shadow species: SHADOW<SPECIES> (SHADOWLUGIA)
# Pictures: Graphics/Items/GHOSTBALL, Battle animations/ball_GHOSTBALL(_open),
# UI/Summary/icon_ball_GHOSTBALL (and the same with SUPERGHOSTBALL).
#===============================================================================
GHOST_BALL_SHADOW_CHANCE = 20   # % (1 in 5)
GHOST_BALL_CHANCES = { GHOSTBALL: GHOST_BALL_SHADOW_CHANCE, SUPERGHOSTBALL: 100 }

module GhostBall
  # :look, :species or nil
  def self.shadow_kind(pkmn)
    return nil if pkmn.respond_to?(:event_look) && pkmn.event_look
    species = GameData::Species.get(pkmn.species).species
    return :look if pbResolveBitmap("Graphics/Pokemon/#{species} SHADOW")
    return :species if GameData::Species.exists?("SHADOW#{species}".to_sym)
    nil
  end
end

GHOST_BALL_CHANCES.each_key do |ball_id|
Battle::PokeBallEffects::OnCatch.add(ball_id, proc { |ball, battle, pkmn|
  kind = GhostBall.shadow_kind(pkmn)
  next unless kind
  next if rand(100) >= GHOST_BALL_CHANCES[ball_id]
  name = pkmn.name
  base = GameData::Species.get(pkmn.species).species
  if kind == :look
    pkmn.event_look = "SHADOW"
    pkmn.name = _INTL("Shadow {1}", pkmn.speciesName) unless pkmn.nicknamed?
  else
    shadow = "SHADOW#{GameData::Species.get(pkmn.species).species}".to_sym
    level  = pkmn.level
    pkmn.species = shadow
    pkmn.level   = level            # the species change forgets the level (growth rates differ)
    pkmn.calc_stats
    if $player&.pokedex
      $player.pokedex.register(pkmn) rescue nil
      $player.pokedex.set_owned(shadow) rescue nil
    end
  end
  battle.pbDisplay(_INTL("The {1} pulled out {2}'s shadow side!", GameData::Item.get(ball_id).name, name))
  GhostBallLog.record(base) if defined?(GhostBallLog)   # the Shadow Log (21 Ghost Favors/005_ShadowLog.rb)
})
end
