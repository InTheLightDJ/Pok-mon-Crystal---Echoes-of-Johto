#===============================================================================
# Holidays: more chats for InTheLight's birthday (April 19) - the week before
# (:pre_birthday, {d} days to go) and the day itself. {1} you, {2} the rival.
# (InTheLight and the mods: their names, never he/she.) No emoji.
#===============================================================================
# _INTL: CHATS
Holidays.more(:pre_birthday, {
  any: [
    [[:n, "Did you know InTheLight's birthday is in {d} days?"], [:p, "The creator?"], [:n, "The creator!"]],
    [[:n, "I'm making a card for InTheLight's birthday."], [:p, "What does it say?"], [:n, "Thanks for the world!"]],
    [[:n, "{d} days till InTheLight's birthday! What should I give?"], [:p, "A bug report?"], [:n, "...Maybe a nice one."]],
    [[:n, "Somebody's planning a party for InTheLight."], [:p, "Who?"], [:n, "Everybody!"]],
    [[:n, "I want to say happy birthday to InTheLight in {d} days. Remind me!"], [:p, "I will!"]],
    [[:n, "I'm baking a cake for InTheLight's birthday."], [:p, "Can you send cake online?"], [:n, "I'll try."]],
    [[:n, "What do you get the one who made the whole world?"], [:p, "A thank you!"], [:n, "Good idea."]],
    [[:n, "InTheLight's birthday is coming! I'm saving a Rare Candy for the occasion."], [:p, "For yourself?"], [:n, "...To celebrate!"]],
    [[:n, "Only {d} days till InTheLight Day!"], [:p, "Is that a real holiday?"], [:n, "It is here!"]],
    [[:n, "Tsune, Deltaray, Plip and Apinhos are planning a surprise for InTheLight."], [:p, "Don't spoil it!"]],
    [[:n, "I'm teaching my Pokemon to sing happy birthday."], [:p, "How's it going?"], [:n, "My Jigglypuff put everyone to sleep."]],
    [[:n, "{d} days! I need to find a present fast."], [:p, "Make something!"]],
    [[:n, "I heard InTheLight likes it when people play the game."], [:p, "Then let's play a lot!"]],
    [[:n, "I'm writing a poem for InTheLight's birthday."], [:p, "Let me hear it!"], [:n, "Roses are red, Poke Balls are too..."]],
    [[:n, "InTheLight's birthday is almost here. I'm so excited!"], [:p, "Me too!"]],
    [[:n, "Should we throw a party in the Pokemon Center?"], [:p, "Nurse Joy might say no."], [:n, "Chansey will say yes."]],
    [[:n, "{d} days to InTheLight's birthday! I'm making confetti."], [:p, "Out of what?"], [:n, "Old Pokedex pages."]],
    [[:n, "I want to give InTheLight a shiny. Any shiny."], [:p, "That's generous!"]],
    [[:n, "InTheLight made this whole world. That's worth a big party."], [:p, "The biggest!"]],
    [[:n, "{d} more days until the best birthday in Johto."], [:p, "Can't wait!"]],
    [[:n, "I'm decorating my house with streamers for InTheLight Day."], [:p, "Festive!"]],
    [[:n, "The Ghost Guy says he's bringing a gift for InTheLight's birthday."], [:p, "What kind of gift?"], [:n, "A door."]]
  ],
  kurt: [
    [[:n, "InTheLight's birthday is in {d} days. I'm carving a special Ball."], [:p, "What kind?"], [:n, "A secret kind."]]
  ],
  oak: [
    [[:n, "{d} days to InTheLight's birthday! The one who made all of this!"], [:p, "Even the Pokedex?"], [:n, "Even the Pokedex!"]]
  ],
  mom: [
    [[:n, "Sweetie, InTheLight's birthday is in {d} days. Don't forget to say happy birthday."], [:p, "I won't, Mom!"]]
  ],
  nurse: [
    [[:n, "{d} days to InTheLight's birthday! Chansey is baking a cake."], [:p, "An egg cake?"], [:n, "Don't ask."]]
  ],
  inthelight: [
    [[:n, "My birthday's in {d} days, {1}. Don't tell anyone."], [:p, "Everyone already knows!"], [:n, "...Oh no."]],
    [[:n, "Tsune, Deltaray, Plip and Apinhos keep whispering around me."], [:p, "I wonder why!"]]
  ]
}, [
  "{u}! inthelights bday in {d} days", "{u} what r u getting inthelight", "{u}! party soon", "{u} {d} days till inthelight day",
  "hey {u} birthday plans?", "{u}! dont forget the bday", "{u} we should throw a party", "{u}! cake soon"
], [
  "{d} more days!", "party!!", "cant wait", "making a card", "cake!", "best bday ever incoming", "u too!",
  "already planned"
])

Holidays.more(:birthday, {
  any: [
    [[:n, "Happy birthday, InTheLight!"], [:p, "Happy birthday, InTheLight!"]],
    [[:n, "It's InTheLight Day! The best day of the year!"], [:p, "After Christmas?"], [:n, "Tied with Christmas."]],
    [[:n, "I made a cake for InTheLight's birthday. My Snorlax ate it."], [:p, "Make another!"]],
    [[:n, "Happy birthday to the one who made this world!"], [:p, "Happy birthday, InTheLight!"]],
    [[:n, "I'm wearing a party hat in honor of InTheLight."], [:p, "Looks great!"]],
    [[:n, "Did you say happy birthday to InTheLight yet?"], [:p, "Not yet!"], [:n, "Go do it! Go go go!"]],
    [[:n, "My Pokemon are singing happy birthday. Very badly."], [:p, "It's the thought that counts!"]],
    [[:n, "Happy InTheLight Day! Confetti for everyone!"], [:p, "Yay!"]],
    [[:n, "I'm thankful InTheLight made this world. Happy birthday!"], [:p, "Me too!"]],
    [[:n, "There's a party in chat for InTheLight. Everyone's there!"], [:p, "On my way!"]],
    [[:n, "Happy birthday, InTheLight! May all your bugs be easy ones."], [:p, "Ha! Good wish."]],
    [[:n, "I made InTheLight a card with all my Pokemon's paw prints."], [:p, "So cute!"]],
    [[:n, "Happy InTheLight Day! I'm giving everyone I meet a Berry."], [:p, "Thank you!"]],
    [[:n, "Even the Ghost Guy said happy birthday today."], [:p, "Was it spooky?"], [:n, "It was sweet. Then spooky."]],
    [[:n, "Happy birthday, InTheLight! Thanks for all the updates!"], [:p, "And all the fun!"]],
    [[:n, "My Jigglypuff sang happy birthday. Everyone fell asleep."], [:p, "Classic Jigglypuff."]],
    [[:n, "I lit a candle for InTheLight's birthday. My Charmander lit forty."], [:p, "That's a lot of candles!"]],
    [[:n, "Happy birthday, InTheLight! This world is the best."], [:p, "The very best!"]],
    [[:n, "I'm celebrating InTheLight's birthday with a battle. Want to join?"], [:p, "Let's go!"]],
    [[:n, "Happy InTheLight Day! The Pokemon seem extra happy today."], [:p, "They know!"]],
    [[:n, "Tsune, Deltaray, Plip and Apinhos threw the best party in chat."], [:p, "I saw!"]],
    [[:n, "Happy birthday to the creator! Long live InTheLight!"], [:p, "Long live InTheLight!"]],
    [[:n, "I'm eating cake for InTheLight. Is that how it works?"], [:p, "That's exactly how it works."]],
    [[:n, "Happy birthday, InTheLight! Here's to many more years and many more updates!"], [:p, "Cheers!"]],
    [[:n, "Somebody tied balloons to my Snorlax."], [:p, "For the birthday?"], [:n, "It's floating a little."]],
    [[:n, "Happy InTheLight Day! Have you had cake yet?"], [:p, "Three slices!"]],
    [[:n, "I want to say thank you to InTheLight. For everything here."], [:p, "Go say it in chat!"]],
    [[:n, "Happy birthday, InTheLight! Even my rival is being nice today."], [:p, "A birthday miracle!"]],
    [[:n, "Happy InTheLight Day, {1}! Did you bring a present?"], [:p, "Just my thanks!"], [:n, "Best present."]],
    [[:n, "I hear InTheLight is going to read every birthday message."], [:p, "Better write a good one!"]],
    [[:n, "Happy birthday, InTheLight! My whole team says so too."], [:p, "Mine too!"]],
    [[:n, "The Pokemon Center has a banner up. Happy Birthday, InTheLight!"], [:p, "Nice!"]],
    [[:n, "I'm making a birthday wish for InTheLight."], [:p, "What is it?"], [:n, "If I tell you, it won't come true!"]],
    [[:n, "Happy birthday, InTheLight! This place wouldn't exist without you."], [:p, "Couldn't agree more."]]
  ],
  kurt: [
    [[:n, "Happy InTheLight Day! I carved a Birthday Ball. It has candles."], [:p, "Is that safe?"], [:n, "Not at all!"]],
    [[:n, "My granddaughter made InTheLight a card. Covered in Slowpoke."], [:p, "Perfect card!"]]
  ],
  oak: [
    [[:n, "Happy birthday, InTheLight! A world full of Pokemon is the best gift."], [:p, "Agreed, Professor!"]],
    [[:n, "I'm adding InTheLight to the Pokedex. Species: Creator!"], [:p, "Ha!"]]
  ],
  elm: [
    [[:n, "Happy InTheLight Day! An egg hatched just for the occasion."], [:p, "A Togepi?"], [:n, "A birthday Togepi!"]]
  ],
  mom: [
    [[:n, "Did you say happy birthday to InTheLight, sweetie?"], [:p, "Yes, Mom!"], [:n, "Good! Manners matter."]]
  ],
  nurse: [
    [[:n, "Happy InTheLight Day! Chansey baked a birthday cake."], [:p, "Can I have a slice?"], [:n, "After your Pokemon are healed!"]]
  ],
  clerk: [
    [[:n, "Happy InTheLight Day! Party hats are free today!"], [:p, "I'll take one!"]]
  ],
  inthelight: [
    [[:n, "Thanks for all the birthday wishes, {1}!"], [:p, "You deserve them!"]],
    [[:n, "Best birthday present? Seeing everyone playing together."], [:p, "Happy birthday!"]],
    [[:n, "I'm another year older and the bug list is another year longer."], [:p, "The Ghost Guy will help!"], [:n, "That's what worries me."]]
  ],
  trainer: [
    [[:n, "Happy InTheLight Day! Birthday battle?"], [:p, "Birthday battle!"]]
  ]
}, [
  "{u}! happy inthelight day", "{u} say hbd to inthelight!", "{u}! its inthelights birthday", "{u} cake time!",
  "{u} happy bday to inthelight!!", "{u}! party in chat", "{u} did u say happy birthday yet", "{u}! confetti!!",
  "happy inthelight day {u}!", "{u} birthday battle?"
], [
  "happy birthday inthelight!", "happy inthelight day!", "hbd inthelight!", "cake!!", "party!!", "already said it!",
  "best day", "confetti!!", "thanks inthelight!", "birthday battle yes"
])

Holidays.more(:pre_birthday, {
  any: [
    [[:n, "{d} days till InTheLight's birthday. I'm wrapping a Poke Ball as a gift."], [:p, "What's inside?"], [:n, "Thanks. Lots of thanks."]],
    [[:n, "I'm learning to bake just for InTheLight Day."], [:p, "How's it going?"], [:n, "The smoke alarm likes it."]],
    [[:n, "InTheLight's birthday is coming up. Spread the word!"], [:p, "I'll tell everyone!"]],
    [[:n, "My Pokemon and I are practicing a birthday dance."], [:p, "Show me!"], [:n, "Not till the big day!"]],
    [[:n, "{d} days! Party hats are sold out already."], [:p, "Make your own!"]],
    [[:n, "I'm saving my best battle for InTheLight's birthday."], [:p, "A birthday battle!"]]
  ]
})

Holidays.more(:birthday, {
  any: [
    [[:n, "Happy birthday, InTheLight! I hope the cake is as good as this game."], [:p, "Big shoes to fill!"]],
    [[:n, "I said happy birthday to InTheLight five times. Too many?"], [:p, "Never too many!"]],
    [[:n, "My Togepi is wearing a party hat for InTheLight."], [:p, "Adorable!"]],
    [[:n, "Happy InTheLight Day! I'm throwing confetti at every Pokemon I see."], [:p, "Even the wild ones?"], [:n, "Especially them."]],
    [[:n, "Somebody wrote happy birthday in the sand on the beach."], [:p, "For InTheLight?"], [:n, "With a Krabby claw."]],
    [[:n, "Happy birthday, InTheLight! Here's to the world you built."], [:p, "Cheers to that!"]],
    [[:n, "My Smeargle painted InTheLight a birthday portrait."], [:p, "Does it look right?"], [:n, "It looks like a Smeargle."]],
    [[:n, "Happy InTheLight Day! Make a wish!"], [:p, "Done!"]],
    [[:n, "The whole server's saying happy birthday. It's wonderful."], [:p, "It really is."]],
    [[:n, "Happy birthday, InTheLight! Every Pokemon in Johto is celebrating."], [:p, "Even Snorlax?"], [:n, "Snorlax is celebrating by sleeping."]],
    [[:n, "I made InTheLight a friendship bracelet. Out of Berry vines."], [:p, "Very thoughtful!"]],
    [[:n, "Happy InTheLight Day! Let's make it the best day of the year."], [:p, "Let's do it!"]]
  ]
})
