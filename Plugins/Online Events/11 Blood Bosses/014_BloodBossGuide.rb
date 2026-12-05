#===============================================================================
# The blood boss guide: an NPC who knows every blood boss.
#
#   Script: pbBloodBossGuide
#
# The NPC lists them; the player picks one to hear how it's found and what
# hurts it, as many as they like, then "That's all". Edit BLOOD_BOSS_GUIDE to
# change what's said (or to leave the weaknesses out).
#===============================================================================
BLOOD_BOSS_GUIDE = [
  [_INTL("Blood Mewtwo"),
   _INTL("Only those marked by its blood can see it. It tears through the routes and towns, breaking everything it finds."),
   _INTL("Nothing can hurt it... except its own confused mind.")],
  [_INTL("Blood Celebi"),
   _INTL("Lose the Bug-Catching Contest, and something stirs in the grass. It undoes what Blood Mewtwo breaks."),
   _INTL("Seeds that drain its life are the only thing that weakens it.")],
  [_INTL("Blood Meloetta"),
   _INTL("Play a song in the Rhythm Game without missing a single note, and she sings back. She follows the other blood bosses."),
   _INTL("Only a mirror image can touch her: a Pokémon that has transformed.")],
  [_INTL("Blood Deoxys"),
   _INTL("It comes for those who have beaten the Elite Four, tearing doors from their frames. Don't stand still around it."),
   _INTL("Moves that end a fight in a single blow cut deep into it.")],
  [_INTL("Blood Cresselia"),
   _INTL("She is sent to hunt someone with 8 badges or more. If her throw catches you, she carries you away."),
   _INTL("Only another blood nightmare can wound her: a Blood Darkrai of your own.")],
  [_INTL("Blood Darkrai"),
   _INTL("He is sent after one trainer, and their world goes dark wherever they go. When it's pitch black, he strikes."),
   _INTL("Light burns him, and so does feeding on his dreams while he sleeps.")],
  [_INTL("Blood Suicune"),
   _INTL("It roams the caves for those with all 16 badges, vanishing when anyone comes near. Sometimes it raids the Game Corner."),
   _INTL("Water only reaches it once it can't move.")],
  [_INTL("Blood Lugia"),
   _INTL("Seal the Shadow Lugia away, and something far worse rises beneath the earth. It hunts in the caves."),
   _INTL("Only a Blood Suicune of your own can wound it.")],
  [_INTL("Blood Ho-Oh"),
   _INTL("It burns atop the Bell Tower while the Shadow Lugia darkens the sky, and leaves with it."),
   _INTL("Only darkness can smother its flames.")],
  [_INTL("Blood Rotom"),
   _INTL("A jackpot on the Game Corner machines can short them out... and let it loose on the routes."),
   _INTL("Only lightning hurts it.")],
  [_INTL("Blood Groudon"),
   _INTL("The earth only quakes for those who carry an old, red mark. Wherever it walks, the sea dries into land."),
   _INTL("Only a Kyogre can wound it... or the sky itself.")],
  [_INTL("Blood Kyogre"),
   _INTL("Blood Groudon's rampage along the coast wakes it. Wherever it swims, the land drowns."),
   _INTL("Only a Groudon can wound it... or the sky itself.")],
  [_INTL("Blood Rayquaza"),
   _INTL("When land and sea clash in the great towns, the sky answers. It hunts every blood boss there is, even in the caves."),
   _INTL("Only a visitor from space, bathed in blood, can hurt it: a Blood Deoxys of your own.")],
  [_INTL("Blood Jirachi"),
   _INTL("On a Sunday afternoon, if someone stands on Mt. Silver, magic happens somewhere on the routes. It means no harm."),
   _INTL("Every move it makes costs it a little of itself. Catch it, and it will grant you wishes.")],
  [_INTL("Blood Ursaluna"),
   _INTL("It only walks under a blood moon, and only a fortune teller can see one coming. Then it waits in the grass, night after night."),
   _INTL("Only an Ursaring can bring it down... and it hits Ursaring hardest of all.")],
  [_INTL("The Blood Gods"),
   _INTL("Three supreme beings walk the New Dimension, one at a time, and they don't like visitors."),
   _INTL("Everything hurts them... just never too much at once.")],
]

def pbBloodBossGuide
  pbMessage(_INTL("There are things out there soaked in blood... I've seen them all."))
  names = BLOOD_BOSS_GUIDE.map { |b| b[0] } + [_INTL("That's all")]
  loop do
    i = pbMessage(_INTL("Which one do you want to hear about?"), names, names.length)
    break if i < 0 || i >= BLOOD_BOSS_GUIDE.length
    name, where, weakness = BLOOD_BOSS_GUIDE[i]
    pbMessage(_INTL("{1}...\n{2}", name, where))
    pbMessage(weakness)
  end
  pbMessage(_INTL("Be careful out there. They don't forgive."))
end
