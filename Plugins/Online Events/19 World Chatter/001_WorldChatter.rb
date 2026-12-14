#===============================================================================
# World Chatter - little bubble chats between the player and the people of the
# world (the bubbles: JackBubble, 14 Minigame Jack). Walk up to someone (within
# RANGE tiles) and now and then the two of you swap a line or two over your
# heads. Nothing to press, nothing stops you; all in this game (no server).
#
# GROUPS says who talks (map / event, or what their event runs), from when
# (a self switch, a badge, a variable...), how often (chance when you come
# near), and which CHATS. {1} in a line is the player's name, {2} the rival's.
# Each chat: [[:n, npc line], [:p, player line], ...] in order.
#
# The same person waits PERSON_GAP seconds before talking again, and nobody
# starts a chat within ANY_GAP seconds of the last one.
#===============================================================================
module WorldChatter
  RANGE       = 3        # tiles (walking distance)
  SCAN_FRAMES = 15
  ANY_GAP     = 20       # seconds between any two chats
  PERSON_GAP  = 240      # seconds before the same person chats again
  LINE_GAP    = 0.25     # seconds between one line ending and the next
  RECENT      = 3        # a group's last few chats aren't picked again
  RIVAL_VAR   = 12       # the rival's name (Route 29 / Elm's lab)

  def self.ss(map, ev, ch) = !!$game_self_switches[[map, ev, ch]]
  def self.rival_named?
    v = $game_variables[RIVAL_VAR]
    v.is_a?(String) && !v.strip.empty?
  end
  def self.badge?(i) = !!($player.badges[i] rescue false)

  # who: [map, event] pairs, or a proc (map_id, event) for anyone matching
  GROUPS = [
    { key: :kurt,      who: [[123, 2]],                  if: -> { ss(123, 2, "D") }, chance: 0.6 },
    { key: :elm,       who: ->(m, e) { e.character_name.to_s =~ /ProfElm|Prof_Elm/ }, if: -> { rival_named? }, chance: 0.6 },
    { key: :oak,       who: ->(m, e) { (m == 81 && e.id == 1) || e.character_name.to_s =~ /Prof_Oak/ }, if: -> { rival_named? }, chance: 0.6 },
    { key: :mrpokemon, who: [[105, 1]],                  if: -> { rival_named? }, chance: 0.6 },
    { key: :mom,       who: ->(m, e) { e.character_name.to_s =~ /MomJohto/ }, if: -> { rival_named? }, chance: 0.7 },
    # Elm's house (New Bark): his wife (ev 4) and son (ev 3) talk to each other
    { key: :elmhome,   who: [[93, 3], [93, 4]], cast: { m: 4, s: 3 }, if: -> { true }, chance: 0.6 },
    { key: :bill,      who: [[228, 14]],                if: -> { ss(228, 14, "B") }, chance: 0.6 },
    { key: :red,       who: [[343, 4]],                  if: -> { true }, chance: 0.5 },
    { key: :redsmom,   who: [[330, 2]],                  if: -> { true }, chance: 0.6 },
    { key: :mahogany,  who: [[302, 3], [302, 4]],        if: -> { ss(302, 4, "B") }, chance: 0.6 },
    { key: :mythical,  who: [[479, 2]],                  if: -> { true }, chance: 0.5 },
    { key: :inthelight, who: [[478, 2]],                 if: -> { true }, chance: 0.6 },
    { key: :oldman,    who: [[239, 4]],                  if: -> { true }, chance: 0.5 },
    { key: :miltank,   who: [[243, 1]],                  if: -> { $game_variables[52].to_i >= 10 }, chance: 0.6 },
    { key: :moomoo,    who: [[243, 2], [243, 3], [244, 2], [244, 3]], if: -> { $game_variables[52].to_i >= 10 }, chance: 0.6 },
    { key: :jasmine,   who: [[139, 2]],                  if: -> { ss(139, 2, "B") }, chance: 0.6 },
    { key: :chuckwife, who: [[143, 1]],                  if: -> { badge?(4) }, chance: 0.6 },
    { key: :whitney,   who: [[129, 3]],                  if: -> { ss(129, 3, "B") }, chance: 0.7 },
    { key: :clair,     who: [[315, 6]],                  if: -> { ss(319, 2, "B") || ss(319, 2, "A") }, chance: 0.6 },
    { key: :dragongym, who: ->(m, e) { m == 315 && e.id != 6 }, if: -> { ss(319, 2, "B") || ss(319, 2, "A") }, chance: 0.4 },
    { key: :vermilion, who: [[181, 13]],                 if: -> { ss(181, 13, "C") }, chance: 0.6 },
    { key: :ghosttown, who: ->(m, e) { m == 510 && e.name.to_s.start_with?("GhostTown") }, if: -> { true }, chance: 0.35 },
    { key: :daycare,   who: [[34, 3], [124, 1], [29, 8]], if: -> { (DayCare.count > 0 rescue false) }, chance: 0.5 },
    # the day's favorite / least favorite bug (BugDays, 021_NetworkBugContest.rb):
    # a hidden thing, only ever hinted at here, in the National Park.
    # {3} the favorite, {4} the least favorite
    { key: :bugday,    who: ->(m, e) { BugDays::PARK.include?(m) }, if: -> { BugDays.chatty? }, chance: 0.6,
      args: -> { [BugDays.fav_name, BugDays.least_name] } },
    { key: :bugwon,    who: ->(m, e) { [36, 37, 232, 233, 234].include?(m) }, if: -> { $stats.bug_contest_wins.to_i > 0 }, chance: 0.5, also: :bug },
    { key: :bug,       who: ->(m, e) { [36, 37, 232, 233, 234].include?(m) }, if: -> { $stats.bug_contest_count.to_i > 0 }, chance: 0.5 },
    { key: :nurse,     who: ->(m, e) { WorldChatter.runs?(e, "pbSetPokemonCenter") }, if: -> { true }, chance: 0.35 },
    { key: :clerk,     who: ->(m, e) { WorldChatter.runs?(e, "pbPokemonMart") }, if: -> { true }, chance: 0.35 },
    # Game Corner: shared lines (CHATS[:gamecorner]) plus each city's own; see 002_GameCornerChats.rb
    { key: :gc_goldenrod, also: :gamecorner, who: ->(m, e) { [17, 194].include?(m) }, if: -> { ($bag.has?(:COINCASE) rescue false) }, chance: 0.4 },
    { key: :gc_celadon, also: :gamecorner, who: ->(m, e) { m == 395 }, if: -> { ($bag.has?(:COINCASE) rescue false) }, chance: 0.4 },
    # rarely: someone you've beaten (their self switch A or B is on)
    { key: :trainer,   who: ->(m, e) { WorldChatter.runs?(e, "TrainerBattle.start") && (ss(m, e.id, "A") || ss(m, e.id, "B")) },
      if: -> { true }, chance: 0.12 }
  ]

  # _INTL: CHATS
  CHATS = {
    kurt: [
      [[:n, "Ah, {1}! Got any Apricorns for me today?"], [:p, "Not yet, Kurt. I'll keep looking!"]],
      [[:p, "How do you carve these so fast?"], [:n, "Sixty years of practice. And a very sharp knife."]],
      [[:n, "A Ball made by hand catches more than Pokémon. It catches respect."], [:p, "...I'll remember that."]],
      [[:n, "My back aches... I was carving Balls all night again."], [:p, "Take a break, Kurt!"], [:n, "A break? Ha! The Apricorns don't wait."]],
      [[:p, "Which Ball is your favorite?"], [:n, "The Fast Ball. It reminds me of my youth."]],
      [[:n, "The Slowpoke in the well look happy again."], [:p, "Nobody's cutting their tails anymore!"]],
      [[:n, "Bring me a Black Apricorn and I'll make you something heavy."], [:p, "Heavy Ball? Deal!"]],
      [[:p, "Kurt, your granddaughter says you snore."], [:n, "She exaggerates! ...Slightly."]],
      [[:n, "Treat every Ball like it's the last one I'll ever make."], [:p, "I'll be careful with them."]]
    ],
    elm: [
      [[:n, "{1}! Any word on {2}?"], [:p, "I'll get our Pokémon back, Professor."]],
      [[:n, "I still can't believe {2} walked right in here..."], [:p, "Next time, lock the window!"]],
      [[:p, "How's the research going?"], [:n, "Slowly! Pokémon Eggs keep surprising me."]],
      [[:n, "Your mom makes a wonderful dinner, by the way."], [:p, "...Professor?"], [:n, "W-we're just friends!"]],
      [[:n, "Are you taking good care of your partner?"], [:p, "The best care!"]],
      [[:p, "Did you ever get that window fixed?"], [:n, "It's on my list. Somewhere near the bottom."]],
      [[:n, "Remember, Pokémon aren't tools. They're friends."], [:p, "I know, Professor."]],
      [[:n, "If you see {2}, tell them... no. Don't tell them anything."], [:p, "I'll let my Pokémon do the talking."]],
      [[:n, "Professor Oak called! He wants to hear about your journey."], [:p, "Tell him I'm on it!"]],
      [[:n, "I finally reorganized my notes! ...They're in a pile now."], [:p, "A neat pile?"], [:n, "A pile."]],
      [[:p, "What are you working on today?"], [:n, "Why some Pokémon only hatch when you're walking!"], [:p, "Did you figure it out?"], [:n, "I walked around the lab for six hours."]],
      [[:n, "{1}! Did you remember to register me in your Pokégear?"], [:p, "Yep!"], [:n, "Then why don't you ever call?"]],
      [[:n, "The police still have no leads on {2}."], [:p, "I'm the lead."], [:n, "Ha! I suppose you are."]],
      [[:n, "Mr. Pokémon sent me another 'great discovery.'"], [:p, "Was it great?"], [:n, "It was an Egg-shaped rock."]],
      [[:n, "Don't mind the mess. Science is messy!"], [:p, "Is that coffee on the floor?"], [:n, "Science coffee."]],
      [[:n, "My aide says I talk to the Pokémon more than to people."], [:p, "Is that true?"], [:n, "The Pokémon listen better."]],
      [[:p, "Professor, why did you pick me?"], [:n, "Because you looked at that Poké Ball like it was a friend."]],
      [[:n, "Your starter seems so proud of you."], [:p, "I'm proud of it too!"]],
      [[:n, "I read a paper last night that said Pokémon can dream."], [:p, "What do they dream about?"], [:n, "I like to think... their trainers."]],
      [[:n, "Have you seen any Pokémon you've never seen before?"], [:p, "Loads!"], [:n, "Tell me EVERYTHING."]],
      [[:n, "Oh! {1}! I didn't hear you come in. I was napping. Researching. Napping."]],
      [[:n, "I keep the starter balls polished in case another kid shows up."], [:p, "Anyone yet?"], [:n, "Not since {2} took one."]],
      [[:p, "Did my mom say anything about me?"], [:n, "Only every five minutes at dinner."]],
      [[:n, "Your mom's stew is a scientific marvel."], [:p, "Professor, you're blushing."], [:n, "It's the lab lights!"]],
      [[:n, "Every journey looks small from the start. Yours doesn't anymore."], [:p, "Thanks, Professor."]],
      [[:n, "Careful out there. Johto's been strange lately."], [:p, "Strange how?"], [:n, "Ghosts. Titans. Things in the ground."]],
      [[:n, "I heard a rumor about a hidden town between Route 30 and 32."], [:p, "...What kind of rumor?"], [:n, "The kind I'm too scared to check."]],
      [[:n, "A Pokémon Egg's shell is softer than you'd think."], [:p, "Have you ever dropped one?"], [:n, "We don't talk about that."]],
      [[:p, "Any new Pokémon in the lab?"], [:n, "A Togepi wandered in. It keeps stealing my pens."]],
      [[:n, "If you ever feel lost out there, come back here. The door's always open."], [:p, "Even the window?"], [:n, "Especially the window. Ha... ha."]],
      [[:n, "Oak says I worry too much."], [:p, "Do you?"], [:n, "I'm worried I worry too much."]],
      [[:n, "Your Pokédex data has been so helpful. I owe you lunch."], [:p, "I'll take it!"], [:n, "Your mom's cooking, though."]],
      [[:n, "Do you have room for one more Pokémon? Asking for a Togepi."], [:p, "Maybe!"]],
      [[:n, "The lab's computer crashed again. I blame Bill."], [:p, "Does Bill know?"], [:n, "Bill blames ME."]],
      [[:n, "When I was your age, I wanted to be a trainer too."], [:p, "What happened?"], [:n, "My Pokémon fell asleep during my first battle."]],
      [[:n, "I'm proud of you, {1}. Truly."], [:p, "...Thanks, Professor."]],
      [[:p, "What's the coolest thing you've ever discovered?"], [:n, "That Pokémon hold items in their Eggs sometimes!"], [:p, "...That's it?"], [:n, "It's VERY exciting!"]],
      [[:n, "Did {2} say anything when you battled?"], [:p, "Mostly insults."], [:n, "Typical."]],
      [[:n, "Remember to give your Pokémon breaks. Even champions need naps."]],
      [[:n, "I should get a security system. Or a Growlithe."], [:p, "Get the Growlithe."], [:n, "Good idea."]],
      [[:n, "I've started cooking at home. Your mom gave me lessons!"], [:p, "How's it going?"], [:n, "The fire department knows me now."]],
      [[:p, "Professor, do Pokémon remember their old trainers?"], [:n, "They never forget kindness."]],
      [[:n, "The radio said you were seen near Goldenrod!"], [:p, "I'm on the radio?!"], [:n, "Well... a caller mentioned you."]],
      [[:n, "I have a theory that Pokémon like you more when you walk with them."], [:p, "Is that why mine follows me?"], [:n, "Exactly!"]],
      [[:n, "Ah! Don't touch that machine! It... beeps."], [:p, "What does it do?"], [:n, "It beeps."]],
      [[:n, "Welcome back to New Bark! Smell that sea breeze?"], [:p, "Smells like home."]],
      [[:n, "I owe you so much, {1}. If you ever need anything, ask."], [:p, "Maybe a new window lock?"], [:n, "...Point taken."]],
      [[:n, "You've seen more of Johto than I have now."], [:p, "Come with me sometime!"], [:n, "Who'd watch the Eggs?"]],
      [[:n, "Every Egg is a promise, {1}. Keep yours."], [:p, "I will."]],
      [[:n, "Stay safe. And eat something that isn't a berry."], [:p, "No promises."]]
    ],
    oak: [
      [[:n, "Ah, {1}! How's that Pokédex filling up?"], [:p, "Slowly but surely!"]],
      [[:n, "Elm was my best student, you know."], [:p, "He still talks about you all the time!"]],
      [[:p, "Professor, is it true you were a great trainer once?"], [:n, "Ho ho! That was a very long time ago."]],
      [[:n, "I hear a trainer called {2} is causing trouble in Johto."], [:p, "Don't worry. I've got it handled."]],
      [[:n, "Every Pokémon you catch is a page of history."], [:p, "Then I'm writing a whole book!"]],
      [[:n, "My grandson never visits anymore..."], [:p, "Want me to say hi if I see him?"], [:n, "Tell him to call his grandpa!"]],
      [[:p, "What's your favorite Pokémon?"], [:n, "That's like picking a favorite star!"]],
      [[:n, "Seen anything new out there? Anything at all?"], [:p, "Too much to list!"], [:n, "Wonderful! Write it all down!"]],
      [[:n, "Did you catch my radio show? Pokémon Talk, every evening!"], [:p, "I listen sometimes!"], [:n, "Only sometimes?"]],
      [[:n, "When I was young, I caught a Pokémon with just a stick."], [:p, "Really?"], [:n, "Well... I fell on it. Same thing."]],
      [[:p, "How many Pokémon are there, Professor?"], [:n, "More every year! Science can barely keep up."]],
      [[:n, "Elm tells me you've been a great help. I'm impressed."], [:p, "He worries about me a lot."], [:n, "That's his way of caring."]],
      [[:n, "A complete Pokédex is a trainer's greatest treasure."], [:p, "What about badges?"], [:n, "Shiny, but quieter."]],
      [[:n, "Ah, the young! So full of energy. My knees are jealous."]],
      [[:n, "Have you met {2}? Elm says they're quite the handful."], [:p, "That's one word for it."]],
      [[:p, "What's the rarest Pokémon you've ever seen?"], [:n, "A Mew. Or a cat. It was very far away."]],
      [[:n, "I give every new trainer the same advice."], [:p, "What is it?"], [:n, "Talk to your Pokémon. They're listening."]],
      [[:n, "My lab smells like Pokémon food. I've stopped noticing."], [:p, "I noticed."]],
      [[:n, "Pallet Town is small, but great trainers come from here."], [:p, "Like who?"], [:n, "Ask the boy who never talks."]],
      [[:n, "Don't let my age fool you. I can still out-research anyone!"], [:p, "Including Elm?"], [:n, "Especially Elm."]],
      [[:n, "There's a Pokémon out there that nobody has ever recorded."], [:p, "You think I'll find it?"], [:n, "Someone has to!"]],
      [[:p, "Do you ever miss battling?"], [:n, "Every day. Then my back reminds me why I stopped."]],
      [[:n, "Oh! Let me guess. You saw something amazing out there."], [:p, "How'd you know?"], [:n, "You have that look."]],
      [[:n, "My grandson used to stand right where you are."], [:p, "Where's he now?"], [:n, "Off being a gym leader, probably."]],
      [[:n, "The Pokédex data you sent made my week!"], [:p, "Glad I could help!"]],
      [[:n, "Here's a fact for you: Psyduck gets headaches. Poor thing."], [:p, "Can we cure it?"], [:n, "Aspirin and naps."]],
      [[:n, "Kanto or Johto, which do you like better?"], [:p, "Hmm... both!"], [:n, "A diplomatic answer!"]],
      [[:n, "I tried to use a computer once. It went poorly."], [:p, "What happened?"], [:n, "I printed my lunch order 400 times."]],
      [[:n, "I hope you're keeping your Pokémon happy, {1}."], [:p, "Always!"], [:n, "Then they'll keep you strong."]],
      [[:n, "Ever seen a Pokémon evolve? Never gets old, does it?"], [:p, "Never!"]],
      [[:p, "Professor, are the rumors about the Ghost Town true?"], [:n, "Some doors are better left closed, {1}."]],
      [[:n, "When you're my age, write a book. People love those."], [:p, "What would I call it?"], [:n, "'How I Beat Everyone.'"]],
      [[:n, "Pokémon and people... we're better together. Always remember that."], [:p, "I will, Professor."]],
      [[:n, "The Starter Pokémon here get restless when trainers visit."], [:p, "They want to come with me!"], [:n, "Ha! Maybe someday."]],
      [[:n, "Tea? I've got some Moomoo Milk too."], [:p, "Milk please!"]],
      [[:n, "I nearly named a Pokémon after myself once."], [:p, "Which one?"], [:n, "Exeggcute. It didn't stick."]],
      [[:n, "Every trainer's journey is different. Yours is a good one."]],
      [[:n, "Pokémon research is a marathon, not a sprint."], [:p, "And you're still running!"], [:n, "Walking briskly, at least."]],
      [[:p, "What's your favorite town?"], [:n, "Pallet, of course. Quiet nights, good friends."]],
      [[:n, "Oh, {1}! Back from the big world, eh?"], [:p, "Just visiting!"], [:n, "Stay for tea, at least!"]],
      [[:n, "Oh dear, I lost my glasses again."], [:p, "They're on your head."], [:n, "...So they are!"]],
      [[:n, "Elm still sends me his Egg reports. Pages and pages."], [:p, "Do you read them?"], [:n, "The first page."]],
      [[:n, "Strong trainers win battles. Great trainers win friends."], [:p, "I'll be both!"]],
      [[:n, "Have you been eating? You look like you've been living on berries."], [:p, "...Maybe."]],
      [[:n, "I see so much of my old self in you. Less hair, though. On me."]],
      [[:n, "Take this advice: never fight a Snorlax on an empty stomach."], [:p, "Its or mine?"], [:n, "Both!"]],
      [[:n, "If you ever find a Pokémon nobody knows, call me first!"], [:p, "Before Elm?"], [:n, "...Call us both."]],
      [[:n, "Go on, the world is waiting. And so is your Pokédex!"]],
      [[:n, "You know, Red's mother asked me about him the other day."], [:p, "Is he okay?"], [:n, "He just needs to call home."]],
      [[:p, "Professor, how old are you really?"], [:n, "Old enough to know better. Young enough to do it anyway!"]]
    ],
    mrpokemon: [
      [[:n, "That Egg came all the way from a friend overseas!"], [:p, "It's in good hands."]],
      [[:n, "Elm told me about {2}. A shame, truly."], [:p, "I'll make it right."]],
      [[:p, "Got any more mysteries for me?"], [:n, "Always! Just not today."]],
      [[:n, "I collect strange things, you know. Odd items, rare Eggs..."], [:p, "Like a Pokémon museum!"]],
      [[:n, "Ever held an Egg to your ear? Try it sometime."], [:p, "...I think it kicked!"]],
      [[:n, "If {2} ever comes by, they'll get a piece of my mind!"], [:p, "Get in line!"]],
      [[:n, "Mind the Route 30 trainers. They get competitive."], [:p, "I noticed."]]
    ],
    mom: [
      [[:n, "{1}! Are you eating well out there?"], [:p, "Mostly berries, Mom."], [:n, "...I'm packing you a lunch."]],
      [[:n, "That {2}... you be careful around them."], [:p, "I can handle {2}, Mom."]],
      [[:n, "Don't forget to change your socks!"], [:p, "MOM! People can hear you!"]],
      [[:p, "Are you saving my money?"], [:n, "Every penny, sweetie. Well... most pennies."]],
      [[:n, "Professor Elm came over for dinner again."], [:p, "Again?!"], [:n, "He's lonely! ...And very polite."]],
      [[:n, "Your father would be so proud of you."], [:p, "...Thanks, Mom."]],
      [[:n, "Remember to call your mother!"], [:p, "I'm literally right here."]],
      [[:n, "Your room's just the way you left it."], [:p, "Messy?"], [:n, "Messy."]],
      [[:n, "The neighbors keep asking about you. You're famous!"], [:p, "Tell them I said hi!"]],
      [[:n, "Did you brush your teeth this morning?"], [:p, "...Yes."], [:n, "That pause says no."]],
      [[:n, "Oh, sweetie, you're so grown up now!"], [:p, "Mom, it's been like a week."], [:n, "A WHOLE week!"]],
      [[:p, "Mom, what was Dad like?"], [:n, "Stubborn. Brave. Terrible cook. You'd have loved him."]],
      [[:n, "I bought you something with your savings!"], [:p, "...What did you buy?"], [:n, "It's a surprise!"]],
      [[:n, "Are you sleeping in the grass again?"], [:p, "Only sometimes!"], [:n, "{1}!"]],
      [[:n, "I saw {2} on the street yesterday. Such rude manners!"], [:p, "Did you say anything?"], [:n, "I gave them THE LOOK."]],
      [[:n, "Your Pokémon are welcome at dinner too, you know."], [:p, "They'll eat everything!"], [:n, "I'll make extra."]],
      [[:n, "Mrs. Next Door's son caught a Rattata. I told her you beat a gym leader."], [:p, "Mom!"], [:n, "What? I'm proud!"]],
      [[:p, "Is Professor Elm coming over again?"], [:n, "Maybe. He's teaching me about Eggs."], [:p, "Sure he is."]],
      [[:n, "Promise me you'll wear a jacket on Mt. Silver."], [:p, "How do you know about Mt. Silver?"], [:n, "Moms know."]],
      [[:n, "I heard about a ghost town on the radio. Don't you DARE go there."], [:p, "...Of course not."]],
      [[:n, "You've got a little dirt on your face. Come here."], [:p, "Mom, not in front of my Pokémon!"]],
      [[:n, "I used to dream about traveling too. Now I dream about you coming home."], [:p, "Aww, Mom."]],
      [[:n, "Don't let anyone tell you you're too young."], [:p, "I won't!"], [:n, "Except me. You're too young to stay out late."]],
      [[:n, "Have you made friends out there?"], [:p, "Lots! And some rivals."], [:n, "Be nice to the rivals too."]],
      [[:n, "If you're ever sad, remember your mom is always here."], [:p, "Thanks, Mom."]],
      [[:p, "What's for dinner?"], [:n, "Your favorite! The one you hated when you were five."]],
      [[:n, "Your room is exactly how you left it. I didn't touch a thing."], [:p, "Did you clean it?"], [:n, "...A little."]],
      [[:n, "I watered the plants and fed the Pidgey outside."], [:p, "We have a Pidgey?"], [:n, "It's family now."]],
      [[:n, "I'm saving money for your future. Or a new couch."], [:p, "Mom!"], [:n, "Kidding! Mostly."]],
      [[:n, "Don't you worry about me. I've got TV and the neighbors."]],
      [[:n, "Everyone in New Bark Town is cheering for you!"], [:p, "All six of them?"], [:n, "Seven! Elm counts twice."]],
      [[:p, "Mom, do you miss me?"], [:n, "Every second. Now go, before I cry."]],
      [[:n, "Did Professor Elm say anything about me?"], [:p, "He said your stew is a scientific marvel."], [:n, "Oh! ...That's nice."]],
      [[:n, "Call me when you get to a new town, okay?"], [:p, "Every town?"], [:n, "Every town."]],
      [[:n, "If {2} ever bothers you, you tell your mother."], [:p, "And what would you do?"], [:n, "Nothing legal."]],
      [[:n, "Look at you! A real trainer!"], [:p, "Mom, people are watching!"], [:n, "Let them watch!"]],
      [[:n, "I packed snacks in your bag. Did you find them?"], [:p, "Those were snacks?"], [:n, "They're rice balls!"]],
      [[:n, "Don't stay up too late battling!"], [:p, "Trainers don't have bedtimes."], [:n, "Mine do."]],
      [[:n, "I knit a scarf for your Pokémon."], [:p, "Which one?"], [:n, "All of them. It's a very long scarf."]],
      [[:n, "I love you, {1}. Be safe."], [:p, "Love you too, Mom."]],
      [[:p, "Mom, I'm going to be the Champion!"], [:n, "I know, sweetie. But first, take out the trash."]],
      [[:n, "Your father wanted to see Johto's every corner. Now you're doing it for him."]],
      [[:n, "The Pokégear bill came in. Who did you call for three hours?"], [:p, "...The radio."], [:n, "Mmhm."]],
      [[:n, "Remember: please and thank you, even to Team Rocket."], [:p, "Even to Team Rocket?"], [:n, "Especially then. It confuses them."]],
      [[:n, "You've got your father's smile. And his messy hair."]],
      [[:n, "A trainer came by asking about you. I said you're out saving the world."], [:p, "Was that true?"], [:n, "Isn't it?"]],
      [[:n, "Need a hug? You look like you need a hug."], [:p, "I'm fine, Mom..."], [:n, "Hug."]],
      [[:n, "When you're Champion, will you still visit your old mom?"], [:p, "Every week!"], [:n, "I'm holding you to that."]],
      [[:n, "I'll leave the porch light on for you, sweetie."]],
      [[:n, "Your Pokémon look thin. Are YOU feeding them?"], [:p, "Every day, Mom!"], [:n, "Feed them twice."]]
    ],
    bill: [
      [[:n, "How's Eevee doing?"], [:p, "Happy and healthy!"], [:n, "That's what I like to hear!"]],
      [[:n, "My PC storage system's running smoother than ever."], [:p, "Never lost a Pokémon yet!"]],
      [[:p, "Bill, do you ever sleep?"], [:n, "Sleep is for people without servers to fix."]],
      [[:n, "Eevee can evolve into so many things. Choose wisely!"], [:p, "I'm still deciding..."]],
      [[:n, "I once turned myself into a Pokémon by accident. Long story."], [:p, "...Please tell me later."]],
      [[:n, "Need more storage? I've got boxes for days."], [:p, "I might, honestly."]],
      [[:n, "Eevee likes to be brushed behind the ears. Just so you know."], [:p, "Noted!"]]
    ],
    red: [
      [[:n, "..."], [:p, "Your mom is on Mt. Silver, you know."], [:n, "...!"]],
      [[:p, "Hey, Red."], [:n, "..."]],
      [[:n, "...Mom?"], [:p, "Still looking for her?"], [:n, "..."]],
      [[:p, "Do you ever talk?"], [:n, "..."], [:n, "...No."]],
      [[:n, "Pikachu misses her cooking."], [:p, "Whoa. He speaks!"]],
      [[:p, "Want a rematch sometime?"], [:n, "...Later."]],
      [[:n, "..."], [:p, "I'll take that as a hello."]]
    ],
    redsmom: [
      [[:n, "Have you seen my son? Red hat, never says a word."], [:p, "He's in Pallet Town looking for YOU!"]],
      [[:n, "Mr. Mime and I have climbed this mountain six times."], [:p, "That's... dedication."]],
      [[:n, "He forgets to eat when he trains..."], [:p, "I'll remind him."]],
      [[:p, "Why not just go home?"], [:n, "Because he'll come here looking for me!"]],
      [[:n, "It's so cold up here. Is he wearing his jacket?"], [:p, "...Probably not."]],
      [[:n, "When I find that boy, he is GROUNDED."], [:p, "Good luck with that."]],
      [[:n, "I got all eight Kanto badges just to get up here."], [:p, "Moms are scary."]]
    ],
    mahogany: [
      [[:n, "Was a Hyper Beam really necessary?"], [:p, "Lance gets... excited."]],
      [[:n, "Thank you for saving us from Team Rocket."], [:p, "Just doing my part!"]],
      [[:n, "The wall is still smoking a little."], [:p, "That's... a feature?"]],
      [[:n, "I think a polite knock would have worked too."], [:p, "Lance doesn't knock."]],
      [[:n, "We can finally sell honest souvenirs again!"], [:p, "What's the bestseller?"], [:n, "Rage Candy Bars. Real ones!"]],
      [[:n, "Lance said he'd pay for the damage. He hasn't."], [:p, "I'll mention it."]],
      [[:p, "How's business?"], [:n, "Better! Nobody's hiding in the basement anymore."]],
      [[:n, "His Dragonite left a tooth mark in my counter."], [:p, "Souvenir!"]],
      [[:n, "That radio signal gave me nightmares. Thank you, truly."], [:p, "The Gyarados are calm now too."]],
      [[:n, "Ahh! Oh, it's just you. I thought it was the Dragonite again."], [:p, "Still jumpy, huh?"]]
    ],
    mythical: [
      [[:n, "The mythical ones move with the moon. Keep watching."], [:p, "I'll keep my eyes open."]],
      [[:p, "Any sightings lately?"], [:n, "The lake ripples when one is near."]],
      [[:n, "Some Pokémon only appear to those who believe in them."], [:p, "I believe!"]],
      [[:n, "I once saw a pink shadow over the water. Just once."], [:p, "Pink? Like... Mew?"], [:n, "I didn't say that."]],
      [[:n, "Patience is the only Poké Ball that never misses."], [:p, "That's deep."]],
      [[:p, "How do you always know where they are?"], [:n, "I listen. The wind talks, if you let it."]],
      [[:n, "They hide from crowds. Go alone, and go quietly."], [:p, "Got it."]]
    ],
    inthelight: [
      [[:n, "Hey {1}! Enjoying the world?"], [:p, "It's awesome!"]],
      [[:n, "Find any bugs? Let me know on Discord!"], [:p, "Will do!"]],
      [[:n, "I built most of this place one tile at a time."], [:p, "It shows!"]],
      [[:p, "Any secrets around here?"], [:n, "Maybe. Ever looked behind a waterfall?"]],
      [[:n, "The Ghost Guy has been acting weird lately. Weirder than usual."], [:p, "Is that even possible?"]],
      [[:n, "Tried the Battle Tower yet?"], [:p, "Not yet!"], [:n, "The girl at the desk is... tired."]],
      [[:n, "Have you said hi to Jack? He's everywhere."], [:p, "He beat me at slots!"]],
      [[:n, "The lake's been busy since the mythicals started showing up."], [:p, "I'm hunting one right now!"]]
    ],
    oldman: [
      [[:n, "She loved the bells of the old tower..."]],
      [[:n, "I told her not to play in there. I told her."], [:p, "I'm so sorry, sir."]],
      [[:n, "Some nights I still hear her laughing near the ashes."]],
      [[:p, "Are you okay, sir?"], [:n, "...No. But thank you for asking."]],
      [[:n, "If you go into the Burned Tower... say hello to her for me."], [:p, "...I will."]],
      [[:n, "She'd be about your age now."]],
      [[:n, "The fire took everything. Even the bells stopped ringing."]],
      [[:n, "She wanted to see the rainbow bird. Just once."], [:p, "Ho-Oh?"], [:n, "She called it the sunset bird."]]
    ],
    miltank: [
      [[:n, "Moo!"]], [[:n, "MOOOO!"], [:p, "Glad you're feeling better!"]], [[:n, "*happy moo*"]],
      [[:p, "Hey, Moomoo!"], [:n, "Moo moo!"]]
    ],
    moomoo: [
      [[:n, "Moomoo is all better! Thanks to you!"], [:p, "She's a tough girl!"]],
      [[:n, "The milk is extra sweet now. Want some?"], [:p, "Yes please!"]],
      [[:p, "How's Moomoo?"], [:n, "Running laps around the barn!"]],
      [[:n, "We named a berry bush after you."], [:p, "Really?!"]],
      [[:n, "Our farm almost closed. You saved it."], [:p, "I just brought berries!"]],
      [[:n, "Moomoo Milk is back on the shelves! Tell your friends!"], [:p, "Free advertising, got it."]]
    ],
    jasmine: [
      [[:n, "Amphy's light is shining brighter than ever."], [:p, "That's great to hear!"]],
      [[:n, "Thank you for the medicine... Amphy says thank you too."], [:p, "Tell Amphy she's welcome."]],
      [[:p, "How's Amphy doing?"], [:n, "She's... wonderful. Thanks to you."]],
      [[:n, "Steel types are tough, but they have gentle hearts."], [:p, "Kind of like you."], [:n, "O-oh..."]],
      [[:n, "The ships make it home safely again. Because of you."], [:p, "Because of Amphy!"]],
      [[:n, "Um... would you like to visit the lighthouse together sometime?"], [:p, "Sure!"], [:n, "O-okay!"]],
      [[:n, "I climb the lighthouse every evening to see Amphy."], [:p, "That's a lot of stairs."]]
    ],
    chuckwife: [
      [[:n, "You actually beat Chuck? Wow."], [:p, "He hits hard though!"]],
      [[:n, "I wish my husband was as tough as you."], [:p, "Uh... thanks?"]],
      [[:n, "He's been training under the waterfall all week to forget you."], [:p, "Oops."]],
      [[:n, "Don't tell Chuck, but you're kind of cute when you battle."], [:p, "...I won't tell him."]],
      [[:n, "He's not a sore loser. He's just... sore."], [:p, "Tell him to stretch!"]],
      [[:n, "Come back soon! It's so quiet without someone strong around."], [:p, "I'll visit!"]],
      [[:n, "Chuck made dinner tonight. It was rice. Just rice."], [:p, "Protein-free?"], [:n, "He says carbs are power."]],
      [[:p, "How's Chuck doing?"], [:n, "One-armed push-ups and pouting."]],
      [[:n, "If you ever need a place to stay in Cianwood... wink."], [:p, "Haha... I'm good, thanks!"]]
    ],
    whitney: [
      [[:n, "*sniff*... I'm not crying. YOU'RE crying."], [:p, "Okay, okay."]],
      [[:n, "Miltank was supposed to win! *sob*"], [:p, "Sorry, Whitney..."]],
      [[:n, "Fine... you're really good. Happy?"], [:p, "A little, yeah."]],
      [[:p, "Rematch sometime?"], [:n, "Only if you go easy! ...Kidding! Maybe."]],
      [[:n, "I bought myself ice cream to feel better. It worked."], [:p, "What flavor?"], [:n, "All of them."]],
      [[:n, "Everyone saw me cry... so embarrassing!"], [:p, "I already forgot about it."]],
      [[:n, "Next time I'm bringing TWO Miltank."], [:p, "That's terrifying."]],
      [[:n, "Don't tell anyone I cried, okay? Pinky promise!"], [:p, "Pinky promise."]]
    ],
    clair: [
      [[:n, "So the elders approved of you. Hmph... fine."], [:p, "Thanks, Clair."]],
      [[:n, "You passed the Dragon's Den test. Don't let it go to your head."]],
      [[:p, "Respect, Clair."], [:n, "...Respect. Yes."]],
      [[:n, "My cousin Lance thinks you're impressive. Don't tell him I agree."], [:p, "My lips are sealed."]],
      [[:n, "Dragons bow to no one. But they nod at you now."]],
      [[:n, "Take care of that Dratini. It chose you as much as you chose it."], [:p, "I will."]]
    ],
    dragongym: [
      [[:n, "Clair's been in a better mood since you passed the test."], [:p, "Is that a good thing?"]],
      [[:n, "You passed the Dragon's Den? Legend."], [:p, "The questions were tough!"]],
      [[:n, "The old men in the Den won't stop talking about you."], [:p, "Hopefully good things."]],
      [[:p, "How's the lava?"], [:n, "Still hot. Still lava."]],
      [[:n, "I've been training dragons ten years. You did it in a week."], [:p, "Beginner's luck?"]]
    ],
    vermilion: [
      [[:n, "My dream house... gone. Again."], [:p, "Groudon's to blame..."]],
      [[:n, "A whole million dollars, up in smoke!"], [:p, "Ouch."]],
      [[:n, "Do you think Groudon has insurance?"], [:p, "...I doubt it."]],
      [[:p, "Want me to help rebuild?"], [:n, "Only if you've got another million lying around."]],
      [[:n, "I'm thinking about building underground this time."], [:p, "Groudon lives underground."], [:n, "...Never mind."]],
      [[:n, "At least the view's nice from the rubble."]],
      [[:n, "I still have the doorknob. Just the doorknob."], [:p, "It's a start!"]]
    ],
    ghosttown: [
      [[:n, "Do you hear the drums? ...No? Good."]],
      [[:n, "The lanterns used to float up and up until they became stars."], [:p, "That's beautiful."]],
      [[:p, "What was the festival like?"], [:n, "Warm. Loud. Alive. Everything we aren't."]],
      [[:n, "Some nights I still smell the smoke."]],
      [[:n, "The beasts don't dream. They only wait."], [:p, "...That's not comforting."]],
      [[:n, "Every thousand years, the ground remembers."]],
      [[:p, "Are you... okay?"], [:n, "I'm dead, dear. But thank you for asking."]],
      [[:n, "The man who sealed them had eyes like a storm."], [:p, "What happened to him?"], [:n, "He never came back."]],
      [[:n, "My lantern is still up there somewhere. It was blue."]],
      [[:n, "Shh. Walk softly. They're listening."], [:p, "...Who is?"], [:n, "Below."]],
      [[:n, "We lit one lantern for every soul. The sky was full that night."]],
      [[:n, "If you ever hear a roar under your feet... don't stop running."], [:p, "Noted. Very noted."]],
      [[:n, "The fountain used to sing. Now it only whispers."]],
      [[:n, "A living one, visiting us? Come back tomorrow. We'll still be here."], [:p, "...Forever?"], [:n, "Forever."]],
      # the town before (a thousand years ago): what they loved, where they were that night
      [[:n, "I raced Rapidash on the long road east. Fastest in the valley."], [:p, "Did you ever lose?"], [:n, "Once. To a Dodrio. Three heads cheat."]],
      [[:n, "We rode Beedrill over the orchards in spring."], [:p, "Beedrill?! Didn't they sting?"], [:n, "Only the ones who fell off."]],
      [[:n, "I was at the starting line when the ground split. My Ponyta ran. I hope it kept running."]],
      [[:n, "Every summer we held the Great Race. Rapidash, Dodrio, Arcanine, all down Main Street."], [:p, "Who won the last one?"], [:n, "Nobody. It never finished."]],
      [[:n, "I was the lantern maker. Three hundred lanterns that last night."], [:p, "All for the festival?"], [:n, "All for the sky. It took them anyway."]],
      [[:n, "My shop sold Apricorn charms. Two for a copper."], [:p, "What did they do?"], [:n, "Nothing. People just liked them."]],
      [[:n, "I was the town's Beedrill keeper. Forty hives on the hill."], [:p, "What happened to them?"], [:n, "They flew before we knew. They always knew first."]],
      [[:n, "I was asleep when it happened. I'm still a little annoyed about that."]],
      [[:n, "We had a Lapras ferry across the lake. A whole family of them."], [:p, "Where's the lake now?"], [:n, "Under your feet, dear."]],
      [[:n, "I was in the bathhouse. Worst possible night to be in the bathhouse."], [:p, "...I'm so sorry."], [:n, "Don't be. The water was warm."]],
      [[:n, "Have you ever ridden a Dodrio? Each head wants to go a different way."], [:p, "Sounds hard!"], [:n, "We had races just to see who'd stay on."]],
      [[:n, "I was the drummer for the festival. I hit the first beat. The ground hit the second."]],
      [[:n, "My Mareep's wool kept the whole street warm in winter."], [:p, "Was it soft?"], [:n, "And sparky. Very sparky."]],
      [[:n, "I sold roasted Oran berries by the fountain. Best stall in town."], [:p, "Do you miss it?"], [:n, "I miss the smell."]],
      [[:n, "Skarmory jousting. Two riders, two birds, one very long stick."], [:p, "That sounds dangerous!"], [:n, "That was the fun part."]],
      [[:n, "I was up on the bell tower when the sky tore open. I saw everything."], [:p, "What did you see?"], [:n, "...Colors that don't have names."]],
      [[:n, "We taught Smeargle to paint the walls for the festival."], [:p, "Is any of it left?"], [:n, "A paw print. By the well. Look."]],
      [[:n, "I was proposing that night. Ring in my hand. She never got to say yes."], [:p, "...Do you think she would have?"], [:n, "She says yes every night now."]],
      [[:n, "We raced Magikarp in the canal. It's harder than it sounds."], [:p, "How do you race a Magikarp?"], [:n, "You don't. You wait. And cheer."]],
      [[:n, "I was the night watch. I saw the first crack in the ground and thought it was a Diglett."], [:p, "It wasn't?"], [:n, "It wasn't."]],
      [[:n, "The children rode Stantler through the snow. The antlers made them dizzy."], [:p, "Dizzy how?"], [:n, "Stantler magic. They laughed for hours."]],
      [[:n, "My Pidgeot carried letters to the next valley. Two days there, two days back."], [:p, "Did the last letter get there?"], [:n, "I like to think so."]],
      [[:n, "Ever played Voltorb toss? Don't. Learn from me."], [:p, "...Is that how you...?"], [:n, "No! But it's how I lost my eyebrows."]],
      [[:n, "I was baking bread for the morning. The morning never came."]],
      [[:n, "Every autumn the Ninetales of the hills came down to warm the town."], [:p, "Wild ones?"], [:n, "We left them bowls of milk. They left us warm nights."]],
      [[:n, "Our blacksmith shod Rapidash. Hooves of fire, shoes of iron."], [:p, "Wouldn't the iron melt?"], [:n, "That's why he was so busy."]],
      [[:n, "I was the town's Chansey nurse. I healed everyone that night that I could reach."], [:p, "That's brave."], [:n, "It wasn't enough."]],
      [[:n, "Tauros rodeo every harvest! Eight seconds, that was the record."], [:p, "Whose record?"], [:n, "Mine. I've had a long time to brag about it."]],
      [[:n, "Over there was the Butterfree garden. A thousand wings at sunrise."], [:p, "It's just rubble now."], [:n, "Look with your heart, dear."]],
      [[:n, "We had a festival the night it all ended. Of course we did. We always had a festival."]],
      [[:n, "I was the town fool. Juggled Exeggcute for the crowds."], [:p, "Did they like it?"], [:n, "The crowd did. The Exeggcute did not."]],
      [[:n, "I was in the orchard picking Apricorns for the Ball maker. My basket was almost full."]],
      [[:n, "Kites! We flew kites with Hoothoot on the strings. Nobody could see them at night but we cheered anyway."]],
      [[:n, "I was at the edge of town, walking home. Ten more steps and I'd have been out."], [:p, "Only ten?"], [:n, "I count them every night."]],
      [[:n, "We raced Swinub across the frozen pond. They never steered. Ever."], [:p, "So who won?"], [:n, "The pond."]],
      [[:n, "My Machoke built half the houses on this street. Strong arms, gentle heart."], [:p, "Is it still here?"], [:n, "Somewhere. Building something."]],
      [[:n, "I was singing on the fountain steps. The fountain sang the last note for me."]],
      [[:n, "Ever heard Jigglypuff choirs? Fifty of them. The whole crowd fell asleep, every concert."], [:p, "That doesn't sound like a good concert."], [:n, "Best naps of my life."]],
      [[:n, "I was a Pokémon racer. Ponyta, then Rapidash. Never lost on the hill."], [:p, "The hill?"], [:n, "Was a hill. Before."]],
      [[:n, "Our elders told us not to dig past the old stones."], [:p, "Did anyone dig?"], [:n, "...Nobody ever listens to elders."]],
      [[:n, "I ran the Ponyta stables. Thirty of them. I let every one loose that night."], [:p, "Did they get out?"], [:n, "Every single one. I watched them go."]],
      [[:n, "On festival nights we put out a bowl for the Ghost-types of the old hill."], [:p, "And now you're the ghosts."], [:n, "Funny how that works."]],
      [[:n, "Beedrill racing was my sport. Hold on tight and don't look at the stinger."], [:p, "Did you win much?"], [:n, "I won a lot of bandages."]],
      [[:n, "I was the town's Unown scribe. Copied their letters onto every door."], [:p, "What did they say?"], [:n, "'Welcome.' Every door said welcome."]],
      [[:n, "My grandmother said the land was older than the sky. I thought she was teasing."]],
      [[:n, "I was at the dance hall. We'd just started the last song."], [:p, "What song?"], [:n, "The one we're still dancing to."]],
      [[:n, "The ground shook like a Snorlax rolling over. Then it shook like something else."]],
      [[:n, "We had a Lanturn lighthouse on the lake. It glowed all night so the boats could come home."], [:p, "Did they come home?"], [:n, "They're all here now."]],
      [[:n, "Cooking contests, every fall. My Charmeleon roasted. I seasoned. We never lost."], [:p, "What was your best dish?"], [:n, "Fire-roasted Apricorn pie."]],
      [[:n, "I was a Pokémon racer's mechanic. Saddles, reins, horseshoes. I fixed it all."], [:p, "Like Ghost Guy fixing doors?"], [:n, "He gets it from somewhere."]],
      [[:n, "I remember the last sunset. Orange, then red. Then a color I won't say."]]
    ],
    daycare: [
      [[:n, "Your Pokémon are doing just fine, dear!"], [:p, "Thanks for looking after them!"]],
      [[:n, "They've been playing together all day."], [:p, "Aww."]],
      [[:p, "Any Eggs yet?"], [:n, "Patience, dear. Love takes time."]],
      [[:n, "Your little one ate three bowls of food today!"], [:p, "That sounds about right."]],
      [[:n, "They're getting stronger every day. My spouse swears by it."], [:p, "Free training!"]],
      [[:n, "Come back soon. They miss you, you know."], [:p, "I miss them too!"]],
      [[:p, "Are they behaving?"], [:n, "Mostly! One of them chased the mailman."]]
    ],
    bug: [
      [[:n, "Back for another contest?"], [:p, "Of course!"]],
      [[:n, "I remember your entry! Nice catch."], [:p, "Thanks!"]],
      [[:p, "What wins the contest?"], [:n, "Big bugs. Rare bugs. Lucky bugs."]],
      [[:n, "Scyther season is the best season."], [:p, "Pinsir is better."], [:n, "Them's fighting words."]],
      [[:n, "Watch out for Beedrill this time."], [:p, "Noted!"]],
      [[:n, "My Caterpie came in last. It tried its best."], [:p, "That's what counts!"]],
      [[:n, "The park's never been so busy. Everyone wants that prize!"]]
    ],
    bugday: [
      [[:n, "Psst. Today's bug is {3}."], [:p, "Says who?"], [:n, "The judges. Don't tell anyone!"]],
      [[:n, "The judges were gushing over a {3} this morning."], [:p, "Good to know!"]],
      [[:p, "Any tips for today?"], [:n, "Catch a {3}. Trust me on this one."]],
      [[:n, "A big {3} could be worth more than usual today..."], [:p, "Really?"], [:n, "You didn't hear it from me."]],
      [[:n, "Today's bug is {3}! Tomorrow? Who knows."]],
      [[:n, "Whatever you do, don't hand the judge a {4} today."], [:p, "What's wrong with {4}?"], [:n, "Ask the judge. Actually, don't."]],
      [[:n, "My {4} scored awful. The judge just frowned at it."], [:p, "Ouch..."]],
      [[:n, "The judges can't stand {4} today. No idea why."], [:p, "Poor thing."]],
      [[:p, "Which bug should I go for?"], [:n, "{3}, today. And steer clear of {4}."]],
      [[:n, "I hear the judges pick a new favorite bug every day."], [:p, "And today's?"], [:n, "{3}! The bigger, the better."]]
    ],
    bugwon: [
      [[:n, "Hey, it's the champ from last time!"], [:p, "Heh, it was just luck."]],
      [[:n, "Everyone's still talking about your winning catch!"], [:p, "It was a big one!"]],
      [[:n, "Champion again? Leave some prizes for the rest of us!"], [:p, "No promises."]]
    ],
    nurse: [
      [[:n, "Welcome back! Your Pokémon look healthy today."], [:p, "Thanks to you!"]],
      [[:p, "Long day?"], [:n, "Every day is a long day at a Pokémon Center!"]],
      [[:n, "Chansey and I are a team. I'd be lost without her."]],
      [[:n, "Remember to rest too! Trainers need healing as well."], [:p, "I'll try."]],
      [[:p, "Do you ever get a day off?"], [:n, "...What's a day off?"]],
      [[:n, "We hope to see you again! But not too soon, okay?"], [:p, "Haha, deal."]],
      [[:n, "Your Pokémon fought hard. You can tell."]],
      [[:p, "Thanks for always being here."], [:n, "That's what we're here for!"]],
      [[:n, "Somebody brought in a Magikarp with a black eye today."], [:p, "How does a Magikarp get a black eye?"], [:n, "Splash. Wall."]],
      [[:n, "Healing machine's warmed up and ready!"], [:p, "Good to know!"]],
      [[:p, "Are all the nurses here sisters?"], [:n, "Haha! We get asked that a lot."], [:p, "...That's not an answer."]],
      [[:n, "Chansey laid an Egg today. We have so many Eggs."], [:p, "What do you do with them?"], [:n, "Omelettes. Kidding!"]],
      [[:n, "Please don't run inside the Pokémon Center!"], [:p, "I was walking!"], [:n, "Fast walking."]],
      [[:n, "A trainer came in with all six Pokémon fainted. Again."], [:p, "Same trainer?"], [:n, "Third time today."]],
      [[:p, "How does the healing machine work?"], [:n, "Science! And a little bit of love."]],
      [[:n, "Your Pokémon have such shiny coats. You take good care of them."], [:p, "I try!"]],
      [[:n, "Have you been using Potions? Your Pokémon look well looked after."]],
      [[:n, "The PC is upstairs if you need it. Bill fixed it last week."], [:p, "Does it work now?"], [:n, "Mostly."]],
      [[:n, "We're open twenty-four hours. Sleep is a myth."], [:p, "Do you need a coffee?"], [:n, "I need ten."]],
      [[:n, "Oh! A Pokémon with a perfect health check. How rare!"], [:p, "Mine?"], [:n, "Yours!"]],
      [[:n, "Shh... someone's Snorlax is asleep in the corner."], [:p, "How long?"], [:n, "Three days."]],
      [[:n, "Nothing makes me happier than a healthy Pokémon."], [:p, "Nothing at all?"], [:n, "Maybe a day off."]],
      [[:n, "Did you know Pokémon can tell when you're worried?"], [:p, "Really?"], [:n, "So smile for them!"]],
      [[:p, "What's the weirdest thing you've healed?"], [:n, "A Voltorb with the hiccups. It was explosive."]],
      [[:n, "Don't forget to stretch before battles. Your Pokémon will thank you."]],
      [[:n, "We have a new policy. No Grimer on the counter."], [:p, "Was there an incident?"], [:n, "There was a smell."]],
      [[:n, "Ah, welcome! The usual?"], [:p, "The usual!"]],
      [[:n, "Every trainer that walks in here has a story. What's yours?"], [:p, "Still writing it!"]],
      [[:n, "A Pokémon Center is a promise: nobody gets left behind."], [:p, "That's beautiful."]],
      [[:p, "Do Pokémon like it here?"], [:n, "They love the healing jingle. It's very catchy."], [:p, "It's stuck in my head."]],
      [[:n, "The ghosts in Ecruteak keep visiting at night."], [:p, "Do you heal them?"], [:n, "I... try not to look."]],
      [[:n, "Jigglypuff sang at the front desk earlier. Everyone fell asleep."], [:p, "Even you?"], [:n, "I'm STILL sleepy."]],
      [[:n, "Tip: always carry an Antidote. Poison doesn't wait."], [:p, "Thanks for the tip!"]],
      [[:n, "You've visited so many Centers. We all know your name now!"], [:p, "Really?"], [:n, "{1}, right? See!"]],
      [[:n, "My Chansey keeps trying to give you Eggs."], [:p, "Tell her thank you!"]],
      [[:n, "Have a nice journey! And come back healthy."], [:p, "I'll try!"]],
      [[:n, "A trainer just tried to heal a rock here. It was a Geodude. Probably."]],
      [[:p, "Ever heal a legendary Pokémon?"], [:n, "Once. It left a feather. I kept it."]],
      [[:n, "Big battle today? Your Pokémon look tired but proud."], [:p, "We won!"], [:n, "Of course you did."]],
      [[:n, "Don't push them too hard, okay? Even the strongest need rest."]],
      [[:n, "Somebody left a Poké Doll in the waiting room. Is it yours?"], [:p, "Nope!"], [:n, "Then it's mine now."]],
      [[:n, "We had a blackout last night. Pikachu saved the day!"], [:p, "A hero!"]],
      [[:n, "Nurses' tip: berries are better than candy. Mostly."], [:p, "Mostly?"], [:n, "Rage Candy Bars are an exception."]],
      [[:p, "Thanks for healing my team."], [:n, "Thanks for trusting us with them."]],
      [[:n, "You look like you've been through a cave. Zubat?"], [:p, "So many Zubat."], [:n, "Ugh, I know."]],
      [[:n, "Every Pokémon here gets a little ribbon when they leave. Did yours?"], [:p, "...They ate it."]],
      [[:n, "Business is slow today. Everyone must be winning!"], [:p, "That's good news!"]],
      [[:n, "Don't worry, your Pokémon are safe here. Always."]],
      [[:n, "I hum the healing jingle in my sleep. My Chansey hums along."], [:p, "That's adorable."]],
      [[:n, "Take care out there, {1}!"], [:p, "You too!"]]
    ],
    clerk: [
      [[:n, "Need Potions? We just restocked!"], [:p, "I'll take a look."]],
      [[:p, "Any sales today?"], [:n, "Everything's on sale! ...At full price."]],
      [[:n, "Poké Balls are flying off the shelves this week."]],
      [[:n, "Don't forget Repels! Caves are scary."], [:p, "Very scary."]],
      [[:p, "Got anything rare?"], [:n, "Check back tomorrow. The shipment's late."]],
      [[:n, "Thank you for shopping with us!"]],
      [[:n, "A trainer bought 99 Potions earlier. Ninety-nine!"], [:p, "Prepared, I guess."]],
      [[:n, "Escape Ropes are cheaper than getting lost!"], [:p, "Words to live by."]],
      [[:p, "Do you ever battle?"], [:n, "Only with the cash register."]],
      [[:n, "Welcome! Can I interest you in a Great Ball?"], [:p, "What's so great about it?"], [:n, "It's right there in the name!"]],
      [[:n, "Full Heals are buy one, get... one. At regular price."], [:p, "So no deal."], [:n, "No deal."]],
      [[:p, "Do you sell Master Balls?"], [:n, "Ha! I wish. We'd be rich."]],
      [[:n, "A kid tried to pay with a Pokémon card earlier."], [:p, "Did it work?"], [:n, "It was a holo. I took it."]],
      [[:n, "Restocking is my cardio."], [:p, "Lots of boxes?"], [:n, "So many boxes."]],
      [[:n, "Ever tried a Lemonade? Restores 70 HP and your soul."], [:p, "My soul?"], [:n, "It's very good lemonade."]],
      [[:n, "We're out of Rare Candy. We've always been out of Rare Candy."]],
      [[:p, "What's your bestseller?"], [:n, "Potions. Trainers keep losing."], [:p, "Not me!"], [:n, "Then buy Revives, just in case."]],
      [[:n, "Paralyze Heal is in aisle two. We only have one aisle."]],
      [[:n, "Oh, you again! My favorite customer."], [:p, "Really?"], [:n, "You pay in full!"]],
      [[:n, "Need Antidotes? The Weedle are out today."], [:p, "Good to know!"]],
      [[:n, "Somebody bought every Repel we had. Something's up in the caves."], [:p, "Zubat season?"], [:n, "Zubat season."]],
      [[:p, "Do you get a discount?"], [:n, "Ten percent. On things I don't need."]],
      [[:n, "Smile! We're filming a commercial."], [:p, "Really?"], [:n, "No. But you smiled!"]],
      [[:n, "We now accept Server Tokens! ...Just kidding. Coins only."]],
      [[:n, "Have you tried X Items? They make your Pokémon feel unstoppable."], [:p, "Are they unstoppable?"], [:n, "Legally, I can't say."]],
      [[:n, "My boss says I talk to customers too much."], [:p, "I don't mind!"], [:n, "Great! So anyway, my cousin..."]],
      [[:n, "That's a nice Bag. Holds a lot, huh?"], [:p, "Never runs out of room!"], [:n, "Magic, I tell you."]],
      [[:n, "Ethers are back in stock! Your moves will thank you."]],
      [[:p, "Anything new today?"], [:n, "New price tags. Same prices."]],
      [[:n, "I count Poké Balls when I can't sleep."], [:p, "How many?"], [:n, "Two hundred and forty-two."]],
      [[:n, "Don't let your Pokémon chew the merchandise, please."], [:p, "Sorry!"]],
      [[:n, "We had a Meowth try to steal coins earlier."], [:p, "Did you catch it?"], [:n, "It's our mascot now."]],
      [[:n, "The secret to a good journey? Pack Potions, pack snacks, pack patience."], [:p, "Sold!"]],
      [[:n, "Every Poké Ball we sell might catch a friend. That's why I love this job."]],
      [[:p, "Can I get a receipt?"], [:n, "Sure! It says 'thank you' in big letters."]],
      [[:n, "Big trip coming up? Let me guess: Ice Path."], [:p, "How'd you know?"], [:n, "You bought twenty Burn Heals."]],
      [[:n, "We give a free Premier Ball for every ten Poké Balls!"], [:p, "Nice!"], [:n, "Company policy. I don't make the rules."]],
      [[:n, "Shopping's the best part of being a trainer, right?"], [:p, "After battling!"], [:n, "Debatable."]],
      [[:n, "A Team Rocket grunt tried to buy Poké Balls in bulk."], [:p, "Did you sell them?"], [:n, "At double price."]],
      [[:n, "Need Escape Ropes? Dark caves are no joke."], [:p, "I've got Flash!"], [:n, "Fancy."]],
      [[:n, "I've worked here ten years. I've sold a million Potions."], [:p, "That's a lot of healing!"]],
      [[:n, "Ahh, a trainer with money. Music to my ears."]],
      [[:p, "Do you ever travel?"], [:n, "I traveled to the stockroom today. Does that count?"]],
      [[:n, "Treat your Pokémon to a Lava Cookie sometime!"], [:p, "Do they like them?"], [:n, "They LOVE them."]],
      [[:n, "We have a new mascot. It's a Slowpoke. It hasn't moved since Tuesday."]],
      [[:n, "Pro tip: Super Repel is worth the extra money."], [:p, "Noted!"]],
      [[:n, "Have a good one, {1}! Come back soon!"], [:p, "Will do!"]],
      [[:n, "You know you're a regular when I start your order before you ask."], [:p, "What's my order?"], [:n, "Ten Potions and a dream."]],
      [[:n, "Thanks for shopping local! The big department store can't beat our smiles."]],
      [[:n, "Need anything? We've got everything. Except what you need."], [:p, "...Great."]]
    ],
    gamecorner: [
      [[:n, "Feeling lucky today?"], [:p, "Always!"]],
      [[:n, "That machine's due for a jackpot. Trust me."], [:p, "You said that yesterday."]],
      [[:p, "How much have you lost?"], [:n, "Lost? I'm investing."]],
      [[:n, "Don't tell my wife I'm here..."], [:p, "Your secret's safe."]],
      [[:n, "I've been on this stool since morning."], [:p, "...It's nighttime."]],
      [[:n, "Seven... seven... come on, seven..."]],
      [[:p, "Any tips?"], [:n, "Quit while you're ahead. I never do."]],
      [[:n, "Nice Coin Case! Is it full yet?"], [:p, "Getting there."]],
      [[:n, "Somebody hit the jackpot earlier. The whole place cheered!"], [:p, "Was it Jack?"], [:n, "It's always Jack."]],
      [[:n, "The coins never sleep, and neither do I."]]
    ],
    trainer: [
      [[:n, "Hey, it's you! I've been training since our battle."], [:p, "I can tell!"]],
      [[:n, "Don't look at me. I'm still recovering from last time."]],
      [[:p, "Good battle the other day!"], [:n, "Easy for you to say..."]],
      [[:n, "You again? My Pokémon still have nightmares."], [:p, "Sorry about that!"]],
      [[:n, "Someday I'll beat you. Not today. But someday."], [:p, "I'll be waiting."]],
      [[:p, "Ready for a rematch?"], [:n, "Give me a week. Or a year."]],
      [[:n, "I told my friends about you. They didn't believe me."]],
      [[:n, "Oh! The trainer who wiped the floor with me!"], [:p, "...Sorry?"]],
      [[:n, "I've been studying your team. I have notes now."], [:p, "Can I see them?"], [:n, "Absolutely not."]],
      [[:n, "You've gotten even stronger. That's not fair."], [:p, "Keep training!"]],
      [[:n, "I switched up my whole team after you beat me."], [:p, "How's that going?"], [:n, "...Badly."]],
      [[:n, "My mom asked how my battle went. I changed the subject."]],
      [[:p, "Hey, no hard feelings, right?"], [:n, "Some hard feelings. A few."]],
      [[:n, "I see you walking by every day. Do you ever rest?"], [:p, "Not really!"]],
      [[:n, "I used to think I was good. Then I met you."], [:p, "You ARE good!"], [:n, "Don't pity me."]],
      [[:n, "You're the one everyone on this route talks about."], [:p, "Good things, I hope."]],
      [[:n, "My Pokémon wave at you every time you pass. Traitors."], [:p, "Hi, little guys!"]],
      [[:n, "I'm not waiting here for a rematch. I just like this spot."], [:p, "Sure you do."]],
      [[:p, "Still standing in the same place?"], [:n, "It's a good place! The grass is nice."]],
      [[:n, "Beat anyone tough lately?"], [:p, "A few gym leaders."], [:n, "...Oh. Cool. Cool cool."]],
      [[:n, "I named my new Pokémon after you. As a warning."], [:p, "A warning?"], [:n, "To never lose again."]],
      [[:n, "I bought a book on type matchups because of you."], [:p, "Learn anything?"], [:n, "Water beats fire. Huge."]],
      [[:n, "Don't battle me today. I'm on a winning streak. Of one."]],
      [[:p, "Your Pokémon look stronger!"], [:n, "Really? You noticed?!"], [:p, "Totally."]],
      [[:n, "Every time you pass, I flinch a little."], [:p, "I'm not that scary!"], [:n, "You are, though."]],
      [[:n, "I almost had you. ALMOST."], [:p, "You really did."], [:n, "...You're just saying that."]],
      [[:n, "Hey! Wanna trade tips? I'll give you one: stop winning."]],
      [[:n, "My rival says you're unbeatable. I said I'd prove him wrong."], [:p, "And?"], [:n, "He was right."]],
      [[:n, "I've been doing push-ups with my Machop. For morale."], [:p, "Is it working?"], [:n, "Machop is winning."]],
      [[:p, "Lovely weather for a battle!"], [:n, "Don't even joke about that."]],
      [[:n, "Oh, it's the walking legend. Hi."], [:p, "Hi!"]],
      [[:n, "I lost to you and then lost to a Rattata. Rough week."], [:p, "Ouch..."]],
      [[:n, "You ever get tired of winning?"], [:p, "Not yet!"], [:n, "Must be nice."]],
      [[:n, "I'm saving up for Rare Candies. For you. I mean, for my rematch."]],
      [[:n, "If you see my old team out there, tell them I'm sorry."], [:p, "Where'd they go?"], [:n, "The PC. Forever."]],
      [[:p, "Your partner looks happy."], [:n, "That's because it doesn't have to fight you today."]],
      [[:n, "I wrote a song about our battle. It's a sad song."], [:p, "Sing it!"], [:n, "Absolutely not."]],
      [[:n, "I told everyone our battle was close."], [:p, "It was close!"], [:n, "We both know it wasn't."]],
      [[:n, "My grandpa beat a trainer like you once. He tells me every day."]],
      [[:n, "Back again? This route's getting crowded with champions."], [:p, "Just passing through!"]],
      [[:n, "I started a fan club. For me. You can't join."], [:p, "Fair enough."]],
      [[:p, "Need any Potions?"], [:n, "From YOU? My pride says no. My wallet says yes."]],
      [[:n, "One day you'll walk by and I'll challenge you. Not today, though."], [:p, "Whenever you're ready."]],
      [[:n, "Did you get taller? Or am I shrinking from shame?"]],
      [[:n, "My Pokémon and I watched you battle someone else. Very educational."], [:p, "Take notes!"], [:n, "We did. Three pages."]],
      [[:n, "Losing to you made me a better trainer. I still hate it."], [:p, "That's growth!"]],
      [[:n, "Psst. Who's the strongest trainer you've fought?"], [:p, "...Honestly? You were up there."], [:n, "REALLY?!"], [:p, "Sure!"]],
      [[:n, "You look like you've seen a Gyarados. Or beaten one."], [:p, "Beaten a few, yeah."]],
      [[:n, "Hello again, champ. Spare a tip for a humble loser?"], [:p, "Train with your heart!"], [:n, "...That's it?"]],
      [[:n, "I'm not mad that you beat me. I'm mad it took two turns."]]
    ]
  }

  # a holiday: the people with no chats of their own (only holiday ones: CHATS has no :holiday)
  HOLIDAY_ANY = { key: :holiday, who: [], if: -> { true }, chance: 0.25 }

  @queue   = []
  @bubbles = []
  @near    = []
  @last_at = {}     # [map, event] => uptime
  @next_any = 0.0
  @recent  = Hash.new { |h, k| h[k] = [] }

  class << self
    # an event's current page runs a script with this in it
    def runs?(ev, text)
      (ev.list || []).any? { |c| [355, 655, 111].include?(c.code) && c.parameters.any? { |p| p.is_a?(String) && p.include?(text) } }
    rescue StandardError
      false
    end

    # (not the wild Pokémon walking around: Overworld Encounters' Game_PokeEvent)
    def visible?(ev)
      return false if defined?(Game_PokeEvent) && ev.is_a?(Game_PokeEvent)
      !ev.character_name.to_s.empty? && !ev.instance_variable_get(:@erased) &&
        ev.opacity.to_i > 0 && !ev.transparent
    end

    def busy?
      !$scene.is_a?(Scene_Map) || $game_temp.message_window_showing || $game_temp.in_menu ||
        pbMapInterpreterRunning? || $game_player.transparent || !@queue.empty? ||
        (defined?(TowerChallenge) && TowerChallenge.active?)
    rescue StandardError
      true
    end

    def group_for(ev)
      map = $game_map.map_id
      g = GROUPS.find do |gr|
        who = gr[:who]
        hit = who.is_a?(Proc) ? who.call(map, ev) : who.include?([map, ev.id])
        hit && gr[:if].call
      end
      # a holiday (20 Holidays): anyone with something to say
      g ||= HOLIDAY_ANY if defined?(Holidays) && Holidays.anyone?(ev)
      g
    rescue StandardError
      nil
    end

    def scan
      now = System.uptime
      map = $game_map.map_id
      near = $game_map.events.values.select do |ev|
        visible?(ev) && (ev.x - $game_player.x).abs + (ev.y - $game_player.y).abs <= RANGE
      end
      keys = near.map { |ev| [map, ev.id] }
      fresh = near.reject { |ev| @near.include?([map, ev.id]) }   # just came near
      @near = keys
      return if now < @next_any
      fresh.shuffle.each do |ev|
        k = [map, ev.id]
        next if @last_at[k] && now - @last_at[k] < PERSON_GAP
        g = group_for(ev) or next
        next unless rand < g[:chance]
        @last_at[k] = now
        @next_any = now + ANY_GAP
        play(ev, g)
        break
      end
    end

    def pick(g)
      # a holiday (20 Holidays): often a holiday chat
      if defined?(Holidays)
        hol = (Holidays.chat_for(g[:key], g[:also]) rescue nil)
        return hol if hol
      end
      pool = (CHATS[g[:key]] || []).map { |c| [g[:key], c] }
      pool += (CHATS[g[:also]] || []).map { |c| [g[:also], c] } if g[:also]
      return nil if pool.empty?
      recent = @recent[g[:key]]
      choices = pool.reject { |_, c| recent.include?(c.object_id) }
      choices = pool if choices.empty?
      chat = choices.sample
      recent << chat[1].object_id
      # no repeat until half the pool has played (at least RECENT)
      recent.shift while recent.length > [[RECENT, pool.length / 2].max, pool.length - 1].min
      chat[1]
    end

    # cast: { m: 4, s: 3 } - two (or more) people on the map talking to each
    # other: each line's speaker is that event (both must be there)
    def speaker(who, ev, g)
      return $game_player if who == :p
      return ev unless g[:cast] && g[:cast][who]
      other = $game_map.events[g[:cast][who]]
      other && visible?(other) ? other : nil
    end

    def play(ev, g)
      chat = pick(g) or return
      chars = chat.map { |who, _| speaker(who, ev, g) }
      return if chars.include?(nil)
      # the whole cast just talked: none of them starts another chat right away
      (g[:cast] || {}).each_value { |id| @last_at[[$game_map.map_id, id]] = System.uptime }
      pname = $player.name rescue ""
      rname = $game_variables[RIVAL_VAR].to_s
      extra = g[:args] ? (g[:args].call rescue []) : []   # {3}, {4}...
      t = System.uptime
      chat.each_with_index do |(who, line), i|
        char = chars[i]
        text = _INTL(line, pname, rname, *extra)
        JackBubble.pieces(text).each do |piece|
          life = JackBubble.life_for(piece)
          @queue << [t, char, piece, life]
          t += life
        end
        t += LINE_GAP
      end
    end

    def update
      unless $scene.is_a?(Scene_Map) && defined?(JackBubble)
        @bubbles.each(&:dispose)
        @bubbles.clear
        @queue.clear
        return
      end
      if Graphics.frame_count % SCAN_FRAMES == 0 && !busy?
        begin
          scan
        rescue StandardError => e
          echoln("[WorldChatter] #{e.message}") if $DEBUG
        end
      end
      # a chat stops when you leave the map
      @queue.reject! { |q| q[1] != $game_player && q[1].respond_to?(:map) && q[1].map != $game_map }
      now = System.uptime
      while (q = @queue.first) && q[0] <= now
        @queue.shift
        @bubbles << JackBubble.new(q[1], q[2], q[3])
      end
      @bubbles.each(&:update)
      @bubbles.reject!(&:disposed?)
    end
  end
end

EventHandlers.add(:on_frame_update, :world_chatter, proc { WorldChatter.update })
