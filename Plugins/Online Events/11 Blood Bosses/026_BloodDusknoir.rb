#===============================================================================
# Blood Dusknoir (server: handlers/blood_dusknoir.js, built by blood_gengar.js
# make()). Blood Darkrai's other minion: Blood Gengar's twin, with the same rules.
# Darkrai calls up one of the two in Ghost Town, at random, and never while one
# of them is out. He drains Ghost Town's ghosts, the Ghost Guy and Ghost Girl,
# and AFK players' teams, and at 100k HP he calls Blood Cresselia out.
#
# Battle: anything hurts him, but no more than BLOOD_GENGAR_TURN_CAP of his
# shared HP a turn. Only a Blood Ball holds him.
#
# His lines over heads, HP bars, drained town ghosts and the AFK drain all come
# on the blood_gengar_* messages (019_BloodGengar.rb: BloodGengarFx, speaker
# "dusknoir"). Only players who see Blood Darkrai see him.
#===============================================================================
BLOOD_DUSKNOIR_SPECIES = :BLOODDUSKNOIR
BLOOD_DUSKNOIR_MOVES   = [:SHADOWPUNCH, :DRAINPUNCH, :WILLOWISP, :ICEPUNCH]

class Battle::BloodDusknoirEncounter < Battle::BloodGengarEncounter
  def net; "blood_dusknoir"; end
  def wounds_text(boss); _INTL("{1} groans! The rest of that sank into its belly!", boss.pbThis); end
  def elsewhere_text; _INTL("Other trainers are fighting {1} too!", @boss_name); end
end

BLOOD_BOSS_SPECIES << BLOOD_DUSKNOIR_SPECIES unless BLOOD_BOSS_SPECIES.include?(BLOOD_DUSKNOIR_SPECIES)

BloodDusknoir = BloodWanderer.new("blood_dusknoir", BLOOD_DUSKNOIR_SPECIES, "Blood Dusknoir", BLOOD_DUSKNOIR_MOVES,
                                  BLOOD_GENGAR_MOVE_SPEED, ["Followers/BLOODDUSKNOIR", "Followers/DUSKNOIR"],
                                  Battle::BloodDusknoirEncounter,
                                  proc { $player && $player.badge_count >= BLOOD_SEE_BADGES })

EventHandlers.add(:on_enter_map, :blood_dusknoir, proc { |_old_map_id|
  BloodDusknoir.destroy_sprite
})
EventHandlers.add(:on_frame_update, :blood_dusknoir, proc {
  BloodDusknoir.tick
})
