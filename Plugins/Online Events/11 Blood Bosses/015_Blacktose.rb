#===============================================================================
# Blacktose (server: handlers/blood_titans.js): a dark brother of Latios and
# Latias. He turns up without a word once 5 or more blood bosses are about at
# once, and is gone again (just as quietly) when fewer than 3 are. Everyone
# sees him. He streaks over the routes and towns at top speed, heals Groudon's
# and Kyogre's scars as he goes (like Blood Celebi and Blood Jirachi), and
# feuds with Blood Rayquaza (the server runs their fights).
#
# The battle: only Splash hurts him (each one a tenth of his HP, shared by
# everyone); only a Blood Ball can catch him.
#===============================================================================
BLACKTOSE_SPECIES    = :BLACKTOSE
BLACKTOSE_MOVES      = [:DRAGONPULSE, :DARKPULSE, :LUSTERPURGE, :NASTYPLOT]
BLACKTOSE_MOVE_SPEED = 6        # 0.05 s a tile: must match BT_MS_PER_TILE (50) in blood_titans.js

class Battle::BlacktoseEncounter < Battle::BloodMewtwoEncounter
  def net; "blood_blacktose"; end
  def weaknesses; []; end
  def defeat_text(by); _INTL("{1} splashed {2} into defeat!", by, @boss_name); end
  def elsewhere_text; _INTL("Someone's Splash has hit {1} elsewhere too!", @boss_name); end

  # a Splash from the player's side: a tenth of his HP
  def splash_hurt(boss)
    return if !boss || boss.fainted?
    old = blood_weak_window
    self.blood_weak_window = :effect
    begin
      boss.pbReduceHP(weakness_chunk(boss))
    ensure
      self.blood_weak_window = old
    end
    pbDisplay(_INTL("The Splash somehow hurt {1}!", boss.pbThis(true)))
    boss.pbFaint if boss.fainted?
  end
end

# Splash (DoesNothingUnusableInGravity): against him it does something
module BlacktoseSplash
  def pbEffectGeneral(user)
    super
    return unless @id == :SPLASH && @battle.is_a?(Battle::BlacktoseEncounter) && !user.opposes?
    @battle.splash_hurt(@battle.battlers[1])
  end
end
Battle::Move::DoesNothingUnusableInGravity.prepend(BlacktoseSplash)

BloodBlacktose = BloodWanderer.new("blood_blacktose", BLACKTOSE_SPECIES, "Blacktose", BLACKTOSE_MOVES,
                                   BLACKTOSE_MOVE_SPEED, ["Followers/BLACKTOSE", "Followers/LATIOS"],
                                   Battle::BlacktoseEncounter)

EventHandlers.add(:on_enter_map, :blood_blacktose, proc { |_old_map_id| BloodBlacktose.destroy_sprite })
EventHandlers.add(:on_frame_update, :blood_blacktose, proc { BloodBlacktose.tick })
