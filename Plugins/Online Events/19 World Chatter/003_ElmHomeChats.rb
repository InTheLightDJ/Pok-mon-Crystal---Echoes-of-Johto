# World Chatter: Elm's house in New Bark Town (map 93). His wife (ev 4, :m)
# and their son (ev 3, :s) talk to each other when you come near (the group
# :elmhome in 001_WorldChatter.rb, cast: { m: 4, s: 3 }). {1} = player name.
# One of them slips: "your dad Ja... I mean, Professor Elm" (Minigame Jack?).
module WorldChatter
  # _INTL: ELM_HOME_CHATS
  ELM_HOME_CHATS = [
    # --- the slip (Jack plays a Water deck...)
    [[:s, "Mom! When I grow up I'm gonna be a Water-type trainer!"], [:m, "Water types? Oh, sweetie, I'm so proud of you."],
     [:m, "That's just how your dad Ja... I mean, Professor Elm would want it."], [:s, "...Who's Ja?"], [:m, "Who wants cookies?!"]],
    # --- growing up
    [[:s, "Mom, how old do I have to be to get a Pokémon?"], [:m, "Older than you are now."], [:s, "That's what you said LAST year!"]],
    [[:s, "I'm gonna catch a Gyarados someday."], [:m, "You cried at a Magikarp last week."], [:s, "It looked at me funny!"]],
    [[:s, "Can I go to Route 29 by myself?"], [:m, "Not without a Pokémon."], [:s, "I have a Pokémon! ...It's a drawing."]],
    [[:s, "When I'm a trainer I'm gonna beat all eight Gyms."], [:m, "And then?"], [:s, "And then I'm coming home for dinner."]],
    [[:s, "{1} got a Pokémon from Dad! Why can't I?"], [:m, "{1} is older."], [:s, "I'm older than I was yesterday!"]],
    [[:s, "I want a Pokémon that can surf so I can go to Cherrygrove without walking."], [:m, "It's a ten minute walk."], [:s, "It's TOO FAR, Mom."]],
    [[:s, "I'm gonna name my first Pokémon after you!"], [:m, "Aww! What name?"], [:s, "Mom."]],
    [[:s, "What was your first Pokémon, Mom?"], [:m, "A Pichu. It shocked me every morning for a year."], [:s, "Is that why your hair does that?"]],
    [[:s, "Can I have a Pikachu like you?"], [:m, "Pikachu is an evolved Pokémon, you know. You'd start with a Pichu."], [:s, "Then I want an evolved one!"]],
    # --- Dad (Elm) at the lab
    [[:s, "Is Dad coming home for dinner?"], [:m, "He said he would."], [:s, "He said that yesterday."], [:m, "...Set a plate anyway."]],
    [[:s, "Mom, why does Dad smell like Pokémon food?"], [:m, "He sleeps at the lab sometimes."], [:s, "With the Pokémon?!"], [:m, "...Sometimes ON them."]],
    [[:s, "Dad said he's studying Pokémon Eggs."], [:m, "He's been studying one Egg for three weeks."], [:s, "Is it a boring Egg?"]],
    [[:s, "Can I go to the lab and help Dad?"], [:m, "Last time you helped, the Totodile got out."], [:s, "He wanted to see the ocean!"]],
    [[:s, "Dad wears his lab coat to bed."], [:m, "I know."], [:s, "Is that normal?"], [:m, "For your father? Yes."]],
    [[:s, "Dad says Pokémon evolve when they're ready."], [:m, "Some do. Some need a stone."], [:s, "Can I evolve with a stone?"], [:m, "No, honey."]],
    [[:s, "I called Dad at the lab and he answered 'Elm Pokémon Research'."], [:m, "He does that to me too."]],
    [[:s, "Dad's phone was ringing in the lab and he didn't hear it."], [:m, "He was probably talking to an Egg."], [:s, "Do Eggs talk back?"]],
    # --- quiet hints (no names)
    [[:s, "Mom, why does Dad keep a deck of cards in his desk?"], [:m, "Every scientist needs... a hobby."], [:s, "It's all Water cards."], [:m, "Homework. Now."]],
    [[:s, "A kid at the Game Corner said there's a guy online who types 'lol' after everything."], [:m, "...Eat your vegetables."]],
    [[:s, "Dad was up late on the computer again."], [:m, "He's... sending research to people."], [:s, "He was laughing at it."], [:m, "Research can be funny."]],
    [[:s, "Who's JACK101?"], [:m, "Where did you hear that name?"], [:s, "On Dad's screen."], [:m, "Bedtime. Right now. It's noon? Bedtime anyway."]],
    # --- home life
    [[:s, "What's for dinner?"], [:m, "Leftovers."], [:s, "Leftovers of what?"], [:m, "Of the leftovers."]],
    [[:s, "I cleaned my room!"], [:m, "Really?"], [:s, "I put everything under the bed. It's very clean on top."]],
    [[:s, "Mom, the TV said a big Pokémon flew over Route 46."], [:m, "Then we stay away from Route 46."], [:s, "Even if it's cool?"], [:m, "ESPECIALLY if it's cool."]],
    [[:s, "Can {1} stay for dinner?"], [:m, "If {1} washes their hands."], [:s, "{1}, wash your hands!"]],
    [[:s, "Mom, I saw a ghost floating by the pond!"], [:m, "There's no such thing as ghosts."], [:s, "He waved at me."], [:m, "...Lock the door tonight."]],
    [[:s, "Why is the sky purple at night sometimes?"], [:m, "That's just the moon."], [:s, "The moon is purple?"], [:m, "Ask your father. He's the scientist."]],
    [[:s, "Mom, can I stay up late?"], [:m, "How late?"], [:s, "Until Dad gets home."], [:m, "...Sweetie, that could be Thursday."]],
    [[:s, "I'm gonna read every book in Dad's office."], [:m, "They're all about Eggs."], [:s, "...I'm gonna read ONE book in Dad's office."]],
    [[:s, "Mom, do Pokémon have moms?"], [:m, "Of course they do."], [:s, "Are they as nice as you?"], [:m, "Nobody is as nice as me."]],
    [[:s, "Is it true Pokémon can understand people?"], [:m, "Most of them understand more than your father does."]],
    [[:s, "Mom, why do you like Pikachu so much?"], [:m, "Because it's cute, it's loyal, and it zaps people who are mean to me."], [:s, "Like Dad?"], [:m, "...Like Dad."]],
    [[:s, "I want to be a Pokémon Professor like Dad!"], [:m, "Really? You'd study Pokémon all day?"], [:s, "No, I'd make other people study them."]],
    [[:s, "Mom, {1} has badges!"], [:m, "That's wonderful, {1}!"], [:s, "I have a badge too!"], [:m, "That's a bottle cap, sweetie."]],
    [[:s, "If I get a Water Pokémon, can it sleep in the bath?"], [:m, "Absolutely not."], [:s, "What if it's a small one?"], [:m, "Still no."]],
    [[:s, "Mom, Dad forgot his lunch again."], [:m, "Run it over to the lab for me?"], [:s, "Can I eat the cookie on the way?"], [:m, "That's the delivery fee."]],
  ].freeze

  CHATS[:elmhome] = ELM_HOME_CHATS
end
