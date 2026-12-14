#===============================================================================
# Holidays: more Easter chats - the week before (:pre_easter, {d} days to go)
# and the day itself. {1} you, {2} the rival. No emoji.
#===============================================================================
# _INTL: CHATS
Holidays.more(:pre_easter, {
  any: [
    [[:n, "{d} days till Easter! I'm painting eggs."], [:p, "Pokemon eggs?"], [:n, "No! Regular eggs! ...Mostly."]],
    [[:n, "Spring is here and the Pokemon are all out!"], [:p, "Easter's almost here too!"]],
    [[:n, "I'm planning an egg hunt for the kids."], [:p, "Where will you hide them?"], [:n, "Everywhere. Even I'll forget."]],
    [[:n, "My Togepi thinks every Easter egg is its sibling."], [:p, "That's adorable."]],
    [[:n, "{d} days to Easter. My Buneary is hopping with excitement."], [:p, "There's no Buneary in Johto."], [:n, "It's very far from home."]],
    [[:n, "I bought chocolate eggs. They're already gone."], [:p, "Already?!"], [:n, "Snorlax."]],
    [[:n, "The flowers are blooming everywhere."], [:p, "Perfect Easter weather!"]],
    [[:n, "I'm dyeing eggs pink, blue and yellow."], [:p, "Like Apricorns!"], [:n, "Exactly!"]],
    [[:n, "Easter's in {d} days. Hide your Exeggcute."], [:p, "Why?"], [:n, "Someone might paint them."]],
    [[:n, "My Pokemon keep finding my hidden eggs. I haven't hidden them yet."], [:p, "Good noses!"]],
    [[:n, "I'm making an Easter basket for my Pokemon."], [:p, "What's in it?"], [:n, "Berries! And one Rare Candy."]],
    [[:n, "Have you seen any Hoppip floating around? Spring's here!"], [:p, "Lots of them!"]],
    [[:n, "{d} days till Easter! My kid wants a Pokemon egg instead of chocolate."], [:p, "Try the Day Care!"]],
    [[:n, "The Day Care man says eggs are popular this week."], [:p, "I wonder why."]],
    [[:n, "My Chansey keeps leaving eggs in my Easter basket."], [:p, "Free eggs!"]],
    [[:n, "I'm sewing bunny ears for my Pokemon."], [:p, "Even the Onix?"], [:n, "...Small ears."]],
    [[:n, "Spring cleaning before Easter. My Pokemon are hiding."], [:p, "They don't want baths!"]],
    [[:n, "{d} days! I can smell the chocolate already."], [:p, "Me too!"]],
    [[:n, "Easter is coming. Time for the big egg hunt!"], [:p, "Can I join?"], [:n, "Everyone can!"]],
    [[:n, "I painted an egg to look like a Voltorb."], [:p, "Don't shake it."], [:n, "Too late."]],
    [[:n, "My Pidgey built a nest in my Easter basket."], [:p, "Let it stay!"]],
    [[:n, "Tsune, Deltaray, Plip and Apinhos are hiding eggs somewhere."], [:p, "Where?!"], [:n, "That's the hunt!"]],
    [[:n, "{d} days to go! Practicing my egg-finding skills."], [:p, "How?"], [:n, "With a Pokedex. Cheating, a bit."]],
    [[:n, "I hear the Bug-types love spring weather."], [:p, "They're everywhere today!"]],
    [[:n, "Easter's almost here and I still haven't bought chocolate."], [:p, "Better hurry!"]],
    [[:n, "I'm planting a garden for Easter. My Oddish is helping."], [:p, "Is it planting itself?"], [:n, "...Yes."]],
    [[:n, "My Pikachu has bunny ears now. It looks like a Pikachu with bunny ears."], [:p, "Cute!"]],
    [[:n, "Only {d} more days of hiding the Easter basket."], [:p, "Where is it?"], [:n, "Nice try."]],
    [[:n, "Spring rain today. Good for the flowers, good for Easter."], [:p, "And good for Lotad!"]],
    [[:n, "{d} days to Easter! I'm baking a cake shaped like an egg."], [:p, "Pokemon egg?"], [:n, "Togepi egg!"]],
    [[:n, "I saw a Skiploom floating over the hills. Spring is here!"], [:p, "So pretty!"]],
    [[:n, "I want to hide an egg so well nobody finds it."], [:p, "Then what?"], [:n, "Then I'll forget where. Every year."]]
  ],
  kurt: [
    [[:n, "{d} days till Easter. I'm painting Apricorns like eggs again."], [:p, "Can I help?"], [:n, "Bring a brush!"]],
    [[:n, "The Slowpoke keep sitting on my painted Apricorns."], [:p, "Trying to hatch them!"]]
  ],
  oak: [
    [[:n, "{d} days to Easter! A great time to study Pokemon eggs!"], [:p, "Any new discoveries?"], [:n, "They're round!"]],
    [[:n, "Spring is when many Pokemon hatch, you know!"], [:p, "Perfect for Easter!"]]
  ],
  elm: [
    [[:n, "{d} days to Easter! My eggs will hatch right on time. Hopefully."], [:p, "Good luck!"]],
    [[:n, "Easter's my favorite holiday. It's all eggs!"], [:p, "Of course it is."]]
  ],
  mom: [
    [[:n, "{d} days to Easter, sweetie! I'm making you a basket."], [:p, "Thanks, Mom!"]]
  ],
  nurse: [
    [[:n, "{d} days to Easter. Chansey is very proud this week."], [:p, "Egg season!"]]
  ],
  daycare: [
    [[:n, "Easter's in {d} days and we've got more eggs than ever."], [:p, "Can I have one?"], [:n, "Bring two Pokemon!"]]
  ],
  inthelight: [
    [[:n, "{d} days till Easter, {1}. Keep an eye out for eggs."], [:p, "What kind?"], [:n, "Every kind."]]
  ]
}, [
  "{d} days till easter {u}!", "{u}! painting eggs?", "{u} spring is here!", "{u}! hoppy almost easter",
  "{u} found any eggs?", "{u}! chocolate time soon", "hey {u} egg hunt soon", "{u} the flowers are out",
  "{u}! {d} more days", "{u} hide ur exeggcute lol"
], [
  "{d} more days!", "painting eggs!", "spring!!", "chocolate pls", "cant wait", "egg hunt!", "hop hop",
  "flowers everywhere", "u too!", "my togepi is excited"
])

Holidays.more(:easter, {
  any: [
    [[:n, "Happy Easter! I found an egg!"], [:p, "Chocolate?"], [:n, "Togepi. It hatched in my hand."]],
    [[:n, "Happy Easter! Want some chocolate?"], [:p, "Yes please!"]],
    [[:n, "The egg hunt is on! Have you found any?"], [:p, "Three!"], [:n, "I found zero. My Psyduck ate them."]],
    [[:p, "Happy Easter!"], [:n, "Happy Easter! Hop hop!"]],
    [[:n, "My Pokemon are wearing bunny ears. All of them."], [:p, "Even the Gyarados?"], [:n, "It was a struggle."]],
    [[:n, "I hid twenty eggs. I can only find twelve."], [:p, "Your Pokemon found the rest?"], [:n, "My Snorlax did."]],
    [[:n, "Happy Easter! Is that an egg behind you?"], [:p, "It's a Voltorb."], [:n, "...Back away slowly."]],
    [[:n, "I painted my egg to look like a Poke Ball."], [:p, "Very creative!"]],
    [[:n, "Happy Easter! I've eaten six chocolate eggs."], [:p, "It's only morning!"], [:n, "Easter rules."]],
    [[:n, "My Togepi found the golden egg!"], [:p, "Lucky Togepi!"]],
    [[:n, "Happy Easter! The flowers are beautiful today."], [:p, "Spring is the best."]],
    [[:n, "I found an egg in the grass. It was an Exeggcute."], [:p, "Put it back!"], [:n, "It followed me home."]],
    [[:n, "Happy Easter! Want to join the egg hunt?"], [:p, "Count me in!"]],
    [[:n, "My kid found more eggs than me. Again."], [:p, "Kids are fast!"]],
    [[:n, "Happy Easter! I'm hopping everywhere today."], [:p, "Why?"], [:n, "Tradition!"]],
    [[:n, "Somebody hid an egg in the Pokemon Center."], [:p, "Did Nurse Joy find it?"], [:n, "Chansey did."]],
    [[:n, "Happy Easter! My Pikachu is in an egg costume."], [:p, "Pikachu egg!"]],
    [[:n, "Spring sun and chocolate. Best day."], [:p, "Happy Easter!"]],
    [[:n, "Happy Easter! I made egg salad for my Pokemon."], [:p, "...From real eggs?"], [:n, "Chicken eggs! Not Pokemon eggs!"]],
    [[:n, "The kids are rolling eggs down the hill."], [:p, "Can I try?"], [:n, "Watch out for the Geodude."]],
    [[:n, "Happy Easter! My Pidgey hid my basket."], [:p, "Smart Pidgey."]],
    [[:n, "I found a chocolate egg from last Easter."], [:p, "Is it still good?"], [:n, "...Probably."]],
    [[:n, "Happy Easter! The Hoppip are floating everywhere today."], [:p, "Spring is here!"]],
    [[:n, "Easter egg hunt winner gets a Rare Candy!"], [:p, "Who won?"], [:n, "My Meowth. It cheated."]],
    [[:n, "Happy Easter! My Pokemon got their own baskets."], [:p, "Spoiled!"]],
    [[:n, "I hid an egg so well even I can't find it."], [:p, "Happy Easter!"], [:n, "Happy Easter. Help me look."]],
    [[:n, "Happy Easter! I'm wearing my best spring hat."], [:p, "It looks great!"]],
    [[:n, "Somebody painted my Exeggcute. Now it's six colors."], [:p, "Very festive!"]],
    [[:n, "Happy Easter! Did you know chocolate counts as breakfast today?"], [:p, "Since when?"], [:n, "Since this morning."]],
    [[:n, "My Buneary is having the best day ever. It's practically its birthday."], [:p, "Happy Easter, Buneary!"]],
    [[:n, "Happy Easter! Watch where you step, there are eggs everywhere."], [:p, "...Oops."]],
    [[:n, "Tsune, Deltaray, Plip and Apinhos hid eggs all over chat."], [:p, "Did you find one?"], [:n, "Just a typo."]],
    [[:n, "Happy Easter! I traded my chocolate for a Berry. Mistake."], [:p, "Big mistake."]],
    [[:n, "My Chansey keeps giving everyone eggs. It's very proud."], [:p, "Happy Easter, Chansey!"]],
    [[:n, "Happy Easter! Want to see the egg I painted? It's a Gengar."], [:p, "Spooky egg!"]],
    [[:n, "The Easter egg hunt is in the park! Go go go!"], [:p, "On my way!"]],
    [[:n, "Happy Easter! Everything is blooming. Even my Bellsprout."], [:p, "Spring!"]],
    [[:n, "Happy Easter, {1}! Did your rival {2} find any eggs?"], [:p, "Not a single one."], [:n, "Ha!"]],
    [[:n, "Happy Easter! May your eggs hatch and your Pokemon be happy."], [:p, "And yours too!"]],
    [[:n, "I ate so much chocolate I'm vibrating."], [:p, "Like a Voltorb?"], [:n, "Don't."]]
  ],
  kurt: [
    [[:n, "Happy Easter! I painted every Apricorn in the shop."], [:p, "They look like eggs!"], [:n, "Don't try to eat them."]],
    [[:n, "My granddaughter found all my painted Apricorns. In five minutes."], [:p, "She's a pro!"]]
  ],
  oak: [
    [[:n, "Happy Easter, {1}! Did you know Togepi is full of happiness?"], [:p, "Like Easter!"]],
    [[:n, "I hid eggs for the new trainers. Real Pokemon eggs, this time!"], [:p, "Professor!"], [:n, "They're very well hidden."]]
  ],
  elm: [
    [[:n, "Happy Easter! Three eggs hatched this morning!"], [:p, "What were they?"], [:n, "Togepi, Togepi and... Togepi."]],
    [[:n, "I'm spending Easter with my eggs. Is that strange?"], [:p, "For you? No."]]
  ],
  mom: [
    [[:n, "Happy Easter, sweetie! I left a basket on your bed."], [:p, "Thanks, Mom!"]],
    [[:n, "Don't eat all your chocolate before lunch!"], [:p, "...Too late."]]
  ],
  nurse: [
    [[:n, "Happy Easter! Chansey brought eggs for everyone."], [:p, "That's so sweet!"]]
  ],
  daycare: [
    [[:n, "Happy Easter! An egg showed up this morning. Want it?"], [:p, "Yes please!"], [:n, "Ha! That one's chocolate."]]
  ],
  inthelight: [
    [[:n, "Happy Easter, {1}! Find any hidden eggs?"], [:p, "Not yet!"], [:n, "Keep looking."]]
  ],
  trainer: [
    [[:n, "Happy Easter! My team today: all egg Pokemon!"], [:p, "Exeggcute?"], [:n, "And Togepi and Chansey!"]]
  ]
}, [
  "happy easter {u}!", "{u}! found any eggs?", "hoppy easter {u}", "{u} chocolate?", "{u}! egg hunt in the park",
  "{u} happy easter!!", "{u} spring!!", "{u}! nice bunny ears", "{u} i found a golden egg", "hop hop {u}",
  "{u}! my togepi says hi", "{u} save me some chocolate"
], [
  "happy easter!", "u too!", "just a voltorb lol", "found 3!", "chocolate pls", "hop hop!", "no eggs yet",
  "egg hunt!", "too much chocolate", "happy easter!!", "my snorlax ate them", "spring vibes"
])
