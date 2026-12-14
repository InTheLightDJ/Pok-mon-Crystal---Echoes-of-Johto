#===============================================================================
# Holidays - on Christmas (and the twelve days before it), Thanksgiving,
# Halloween, Easter, April Fools' Day, InTheLight's birthday (April 19) and the
# Fourth of July (this PC's date), the bubble chats get holiday lines:
#   - World Chatter (19): you and the people of the world (Kurt, Oak, Elm, Mom,
#     the nurses, the clerks, trainers, InTheLight...). On a holiday anyone with
#     something to say (a Show Text) can chat too (WorldChatter::HOLIDAY_ANY)
#   - Player Bubbles (15): the "hi"s between players
# Any day: meeting a mod (Tsune, Deltaray, Plip, Apinhos), a hello of its own.
# The week before each one (Christmas: the twelve days) has lead-up chats
# (:pre_halloween, ... and :countdown). Most of the lines are in 002-008
# (Holidays.more); someone with chats of their own also says the :any ones.
# No emoji (the game's font). {1} you, {2} the rival, {d} days to go.
#===============================================================================
module Holidays
  CHAT_CHANCE   = 0.6    # a holiday: the chance a chat is a holiday one
  GREET_CHANCE  = 0.6    # a holiday: the chance a "hi" is a holiday one
  MOD_CHANCE    = 0.6    # meeting a mod: their own hello

  def self.easter(y)
    a = y % 19; b = y / 100; c = y % 100; d = b / 4; e = b % 4
    f = (b + 8) / 25; g = (b - f + 1) / 3; h = (19 * a + b - d - g + 15) % 30
    i = c / 4; k = c % 4; l = (32 + 2 * e + 2 * i - h - k) % 7; m = (a + 11 * h + 22 * l) / 451
    [(h + l - 7 * m + 114) / 31, ((h + l - 7 * m + 114) % 31) + 1]
  end

  def self.thanksgiving(y)
    first = Time.local(y, 11, 1).wday
    [11, 1 + ((4 - first + 7) % 7) + 21]
  end

  LEAD_DAYS = 7          # the week before a holiday has lead-up chats ({d} days to go)

  def self.days_to(y, md, t)
    ((Time.local(y, md[0], md[1]) - Time.local(t.year, t.mon, t.day)) / 86400.0).round
  end

  # Christmas tree season (Dec 13-28; the :countdown chats keep their own
  # Dec 13-24 dates). Switch 118 is named "s:Holidays.twelve_days?" so events
  # can use it as a page condition; it's on only on those days.
  def self.twelve_days?
    t = Time.now
    t.mon == 12 && t.day >= 13 && t.day <= 28
  end

  # { key:, days: } or nil
  def self.today
    t = Time.now
    m = t.mon; d = t.day; y = t.year
    return { key: :christmas } if m == 12 && d == 25
    return { key: :countdown, days: 25 - d } if m == 12 && d >= 13 && d <= 24
    return { key: :halloween } if m == 10 && d == 31
    return { key: :thanksgiving } if [m, d] == thanksgiving(y)
    return { key: :easter } if [m, d] == easter(y)
    return { key: :aprilfools } if m == 4 && d == 1
    return { key: :birthday } if m == 4 && d == 19
    return { key: :july4 } if m == 7 && d == 4
    # the week before one (the nearest, if two are close)
    lead = [[:pre_halloween, [10, 31]], [:pre_thanksgiving, thanksgiving(y)], [:pre_easter, easter(y)],
            [:pre_aprilfools, [4, 1]], [:pre_birthday, [4, 19]], [:pre_july4, [7, 4]]]
    best = lead.map { |k, md| [k, days_to(y, md, t)] }.select { |_, n| n.between?(1, LEAD_DAYS) }.min_by { |_, n| n }
    return { key: best[0], days: best[1] } if best
    nil
  rescue StandardError
    nil
  end

  # more chats / greetings for a holiday (the files after this one)
  def self.more(key, chats = {}, greets = [], replies = [])
    h = (CHATS[key] ||= {})
    chats.each { |g, list| (h[g] ||= []).concat(list) }
    gr = (GREETS[key] ||= [[], []])
    gr[0].concat(greets)
    gr[1].concat(replies)
  end

  # _INTL: CHATS - holiday => { World Chatter group (or :any) => chats }
  CHATS = {
    christmas: {
      kurt: [
        [[:n, "Merry Christmas, {1}! I carved you something special."], [:p, "A Poke Ball?"], [:n, "A Poke Ball with a little bow on it. Ho ho!"]],
        [[:p, "Merry Christmas, Kurt!"], [:n, "Merry Christmas! Even the Slowpoke got stockings this year."]],
        [[:n, "Every Christmas I carve one Ball for each Apricorn tree. A thank-you."], [:p, "That's beautiful, Kurt."]],
        [[:n, "My granddaughter wrapped the Apricorns. All of them. Individually."], [:p, "...That's a lot of wrapping."]],
        [[:n, "A red Apricorn and a white one, side by side. Looks like Christmas, eh?"], [:p, "It really does!"]]
      ],
      oak: [
        [[:n, "Merry Christmas, {1}! Did you bring me any Pokedex data?"], [:p, "It's Christmas, Professor!"], [:n, "Ho ho! Science never takes a holiday!"]],
        [[:p, "Merry Christmas, Professor Oak!"], [:n, "And to you! I'm spending it with Delibird. For research."]],
        [[:n, "Ah, {1}! Have you seen a Delibird deliver a present? Fascinating!"], [:p, "Is that... research?"], [:n, "Christmas research!"]],
        [[:n, "My grandson sent me a card! Four words. Four!"], [:p, "What did it say?"], [:n, "'Smell ya later, Gramps.'"]],
        [[:n, "Every Christmas I hide a Pokedex page in the tree."], [:p, "Why?"], [:n, "So I find it next year! Ho ho!"]]
      ],
      elm: [
        [[:n, "Merry Christmas, {1}! Careful, the eggs are wearing tiny hats."], [:p, "Eggs... in hats?"], [:n, "Festive research!"]],
        [[:p, "Merry Christmas, Professor Elm!"], [:n, "Merry Christmas! My wife says no research today. ...I'm hiding a notebook."]]
      ],
      mom: [
        [[:n, "Merry Christmas, sweetie! I made your favorite."], [:p, "Thanks, Mom! Merry Christmas!"]],
        [[:n, "I put some of your money toward presents. For you! Mostly."], [:p, "...Mostly?"]],
        [[:n, "Wear a scarf out there! And call me later!"], [:p, "I will, Mom."]]
      ],
      nurse: [
        [[:n, "Merry Christmas! Your Pokemon got a candy cane each."], [:p, "Merry Christmas, Nurse Joy!"]],
        [[:n, "Chansey and I are working Christmas. Again."], [:p, "Thank you for always being here."], [:n, "Aww!"]]
      ],
      clerk: [
        [[:n, "Merry Christmas! Gift wrap is free today!"], [:p, "Even for Potions?"], [:n, "Even for Potions!"]],
        [[:p, "Merry Christmas!"], [:n, "Merry Christmas! Buy one Poke Ball, get... one Poke Ball."]]
      ],
      inthelight: [
        [[:n, "Merry Christmas, {1}! Thanks for playing this year."], [:p, "Merry Christmas! Thanks for making it!"]],
        [[:n, "Tsune, Deltaray, Plip and Apinhos are getting a gift too. Best mods ever."], [:p, "They deserve it!"]]
      ],
      any: [
        [[:n, "Merry Christmas!"], [:p, "Merry Christmas!"]],
        [[:p, "Merry Christmas!"], [:n, "Merry Christmas, {1}!"]],
        [[:n, "Did you get anything good this year?"], [:p, "A Rare Candy!"], [:n, "Lucky!"]],
        [[:n, "Brr! Snow on Christmas! Perfect!"], [:p, "It's beautiful."]],
        [[:p, "Happy holidays!"], [:n, "Happy holidays to you too!"]],
        [[:n, "My Delibird delivered all our presents. Late. But it delivered."], [:p, "Good Delibird!"]],
        [[:n, "Ho ho ho!"], [:p, "Ho ho ho!"]]
      ]
    },
    countdown: {
      kurt: [
        [[:n, "Only {d} days till Christmas, and I've got Ball orders up to my ears!"], [:p, "Need help?"], [:n, "Ha! Just bring Apricorns!"]],
        [[:n, "I'm carving Christmas Balls. Red and white, of course."], [:p, "Aren't all Poke Balls red and white?"], [:n, "...Exactly. Very festive."]]
      ],
      oak: [
        [[:n, "Only {d} days till Christmas! I still haven't sent my cards."], [:p, "How many cards?"], [:n, "One per Pokemon species!"]],
        [[:n, "Have you seen Delibird around? I'm counting them before Christmas."], [:p, "I'll keep an eye out!"]]
      ],
      mom: [
        [[:n, "{d} days till Christmas, sweetie! Will you be home?"], [:p, "I'll try, Mom!"]]
      ],
      any: [
        [[:n, "{d} days till Christmas!"], [:p, "I can't wait!"]],
        [[:p, "Done your Christmas shopping?"], [:n, "Not even close!"]],
        [[:n, "The Goldenrod tree is up! Have you seen it?"], [:p, "Not yet!"]],
        [[:n, "I hear Delibird are coming early this year."], [:p, "Only {d} days to go!"]]
      ]
    },
    thanksgiving: {
      kurt: [
        [[:n, "Happy Thanksgiving, {1}! I'm thankful for every Apricorn you bring me."], [:p, "Happy Thanksgiving, Kurt!"]],
        [[:n, "My granddaughter's cooking. Don't tell her, but I'm scared."], [:p, "I won't say a word."]]
      ],
      oak: [
        [[:n, "Happy Thanksgiving, {1}! I'm thankful for every Pokemon in the world!"], [:p, "Every single one?"], [:n, "Even Magikarp!"]],
        [[:p, "Happy Thanksgiving, Professor!"], [:n, "And to you! Pass the stuffing! ...Oh, sorry. Habit."]]
      ],
      mom: [
        [[:n, "Happy Thanksgiving! I'm thankful for you, sweetie."], [:p, "I'm thankful for you too, Mom."]]
      ],
      inthelight: [
        [[:n, "Happy Thanksgiving, {1}! Thankful for everyone who plays."], [:p, "Thankful for the game!"]],
        [[:n, "And thankful for Tsune, Deltaray, Plip and Apinhos. This place runs on them."], [:p, "Best mods around!"]]
      ],
      any: [
        [[:n, "Happy Thanksgiving!"], [:p, "Happy Thanksgiving!"]],
        [[:p, "What are you thankful for?"], [:n, "My Pokemon. And pie."]],
        [[:n, "I ate so much I can't move."], [:p, "Same."]],
        [[:n, "Somebody's Farfetch'd is hiding again."], [:p, "Smart bird."]]
      ]
    },
    halloween: {
      kurt: [
        [[:n, "Happy Halloween, {1}! I carved a Ball that looks like a pumpkin."], [:p, "Does it catch ghosts?"], [:n, "It catches compliments!"]],
        [[:n, "Mind the well tonight. The Slowpoke are dressed as Gastly."], [:p, "...Spooky."]],
        [[:p, "Trick or treat, Kurt!"], [:n, "Here, an Apricorn! ...What? It's a fruit!"]],
        [[:n, "Back in my day, we hollowed out Apricorns for Halloween."], [:p, "That sounds sticky."], [:n, "Very sticky."]]
      ],
      oak: [
        [[:n, "Happy Halloween, {1}! I'm dressed as a Pokedex!"], [:p, "...Is that a box?"], [:n, "A Pokedex box!"]],
        [[:p, "Trick or treat, Professor!"], [:n, "Ho ho! Here's a Pokedex entry on Gengar. Spooky, isn't it?"]],
        [[:n, "Halloween is perfect for studying Ghost-types!"], [:p, "Have you seen the Ghost Guy?"], [:n, "...We don't speak of the Ghost Guy."]],
        [[:n, "I once tried to register a ghost in the Pokedex. It registered ME."], [:p, "...What?"], [:n, "Never again."]]
      ],
      elm: [
        [[:n, "Happy Halloween! I'm going as a Togepi egg!"], [:p, "Very... round."], [:n, "Thank you!"]]
      ],
      mom: [
        [[:n, "Happy Halloween, sweetie! Don't eat all your candy at once!"], [:p, "No promises, Mom!"]],
        [[:n, "Be careful near the Burned Tower tonight, okay?"], [:p, "I will, Mom."]]
      ],
      nurse: [
        [[:n, "Happy Halloween! Chansey is dressed as a Gengar. Isn't she cute?"], [:p, "...Terrifying, actually."]],
        [[:n, "Lots of scared Pokemon tonight. Somebody saw the Ghost Girl."], [:p, "She's harmless!"]]
      ],
      clerk: [
        [[:n, "Happy Halloween! Repels are half price tonight. You'll need them."], [:p, "For ghosts?"], [:n, "For everything."]]
      ],
      ghosttown: [
        [[:n, "Happy Halloween, living one. Tonight we all dance."], [:p, "Can I watch?"], [:n, "Tonight you can join."]],
        [[:n, "The lanterns turned orange. It is our night again."], [:p, "Happy Halloween!"]],
        [[:n, "Have you come for the festival? Tonight it is almost the same."], [:p, "...Almost?"], [:n, "Almost."]],
        [[:p, "Trick or treat!"], [:n, "We have no treats, child. Only stories."]]
      ],
      inthelight: [
        [[:n, "Happy Halloween, {1}! The ghosts are extra busy tonight."], [:p, "I noticed!"]],
        [[:n, "Plip carved a fox pumpkin. Deltaray carved a ban hammer."], [:p, "And Tsune?"], [:n, "Tsune ate the pumpkin seeds."]],
        [[:n, "Apinhos dressed up as the Ghost Guy. The Ghost Guy was not amused."], [:p, "Ha!"]]
      ],
      gamecorner: [
        [[:n, "Happy Halloween! The slots have pumpkins on them tonight."], [:p, "Pumpkin pays?"], [:n, "Pumpkin pays nothing."]]
      ],
      any: [
        [[:n, "Happy Halloween!"], [:p, "Happy Halloween!"]],
        [[:n, "Boo!"], [:p, "Ah!"], [:n, "Ha! Happy Halloween!"]],
        [[:p, "Trick or treat!"], [:n, "Here, take a candy!"]],
        [[:n, "What are you going as?"], [:p, "A Pokemon trainer."], [:n, "...That's just you."]],
        [[:n, "Did you see the Ghost Guy tonight?"], [:p, "Not yet!"], [:n, "Don't look behind you."]],
        [[:n, "I heard the Ghost Girl giggling near the tower."], [:p, "Spooky!"]],
        [[:p, "Nice costume!"], [:n, "I'm not wearing a costume."]],
        [[:n, "Every Gastly in Johto is out tonight."], [:p, "Better hold onto my Poke Balls."]],
        [[:n, "Stay away from the Burned Tower tonight."], [:p, "Why?"], [:n, "They're having a party."]],
        [[:n, "I carved a Haunter pumpkin! It keeps licking me."], [:p, "...That's a real Haunter."]],
        [[:p, "Happy Halloween! Got any candy?"], [:n, "I ate it all. Sorry."]],
        [[:n, "My Pokemon won't stop staring at the corner tonight."], [:p, "...Let's not look."]]
      ]
    },
    easter: {
      kurt: [
        [[:n, "Happy Easter, {1}! I painted the Apricorns like eggs."], [:p, "They look great!"], [:n, "The Slowpoke tried to eat one."]]
      ],
      oak: [
        [[:n, "Happy Easter, {1}! Have you seen a Togepi hatch? Marvelous!"], [:p, "Happy Easter, Professor!"]],
        [[:n, "I hid eggs in the lab! ...Pokemon eggs. Please give them back."], [:p, "I'll keep an eye out."]]
      ],
      any: [
        [[:n, "Happy Easter!"], [:p, "Happy Easter!"]],
        [[:p, "Find any eggs?"], [:n, "Just one. It was a Voltorb."]],
        [[:n, "My Buneary is having the best day."], [:p, "It's her holiday!"]],
        [[:n, "Chocolate for breakfast! It's allowed today."], [:p, "Is it?"], [:n, "It is now."]]
      ]
    },
    aprilfools: {
      kurt: [
        [[:n, "{1}! I've stopped making Poke Balls. I make hats now."], [:p, "WHAT?!"], [:n, "April Fools! Ho ho!"]],
        [[:p, "Kurt, your Apricorns are all gone!"], [:n, "WHAT?!"], [:p, "April Fools!"], [:n, "...You'll give an old man a heart attack."]],
        [[:n, "Every Ball I made today is a Master Ball."], [:p, "Really?"], [:n, "No. April Fools."]]
      ],
      oak: [
        [[:n, "{1}, I've discovered a new Pokemon! It's called Oakachu!"], [:p, "Really?!"], [:n, "April Fools! Ho ho!"]],
        [[:p, "Professor, Mew is outside!"], [:n, "WHERE?!"], [:p, "April Fools!"], [:n, "...That was cruel, {1}."]],
        [[:n, "I'm retiring. Elm gets the Pokedex."], [:p, "No way!"], [:n, "April Fools! Elm couldn't handle it."]],
        [[:n, "Are you a boy or a girl?"], [:p, "Professor, it's me."], [:n, "April Fools! ...Mostly."]]
      ],
      elm: [
        [[:n, "{1}, the egg hatched into a Mewtwo!"], [:p, "WHAT?!"], [:n, "April Fools! It's a Togepi. Again."]]
      ],
      mom: [
        [[:n, "Sweetie, I spent all your money!"], [:p, "MOM!"], [:n, "April Fools! ...I spent half."]]
      ],
      nurse: [
        [[:n, "I'm sorry, your Pokemon turned into Magikarp."], [:p, "WHAT?"], [:n, "April Fools! They're perfectly healthy!"]]
      ],
      clerk: [
        [[:n, "Everything is free today!"], [:p, "Really?!"], [:n, "April Fools! That'll be 200."]]
      ],
      inthelight: [
        [[:n, "{1}, I'm deleting the game tomorrow."], [:p, "NO!"], [:n, "April Fools! Never."]],
        [[:n, "Tsune is the admin now. Deltaray runs the Game Corner. Plip is Champion."], [:p, "Really?"], [:n, "April Fools! ...but imagine."]],
        [[:n, "Apinhos found a bug that makes every Pokemon shiny."], [:p, "Is that true?!"], [:n, "April Fools."]]
      ],
      any: [
        [[:n, "Your shoe's untied!"], [:p, "Where?"], [:n, "April Fools!"]],
        [[:p, "There's a shiny behind you!"], [:n, "Where?!"], [:p, "April Fools!"]],
        [[:n, "Did you hear? The Game Corner is closing forever!"], [:p, "No way!"], [:n, "April Fools!"]],
        [[:n, "The Ghost Guy is right behind you."], [:p, "Nice try. April Fools, right?"], [:n, "...Sure."]],
        [[:p, "Your Pokemon looks sick!"], [:n, "WHAT?!"], [:p, "April Fools!"], [:n, "Not funny!"]],
        [[:n, "I just caught a Mew!"], [:p, "Really?"], [:n, "April Fools! It was a Ditto."]],
        [[:n, "Don't trust anyone today."], [:p, "Including you?"], [:n, "Especially me."]],
        [[:p, "I just beat the Elite Four in one turn."], [:n, "April Fools?"], [:p, "...April Fools."]]
      ]
    },
    birthday: {
      inthelight: [
        [[:n, "It's my birthday today!"], [:p, "Happy birthday, InTheLight!"], [:n, "Thanks, {1}!"]],
        [[:p, "Happy birthday! Thanks for making this world!"], [:n, "Thanks for playing in it!"]],
        [[:n, "Tsune, Deltaray, Plip and Apinhos threw me a party in chat."], [:p, "Best mods ever!"], [:n, "Best mods ever."]],
        [[:n, "Another year older. Still fixing bugs."], [:p, "The Ghost Guy can help!"], [:n, "Ha! He makes more doors than he fixes."]]
      ],
      kurt: [
        [[:n, "Did you hear? It's InTheLight's birthday. I carved a Ball for the occasion."], [:p, "What kind?"], [:n, "A Birthday Ball! It has frosting."]]
      ],
      oak: [
        [[:n, "Today is InTheLight's birthday! The one who made this whole world!"], [:p, "Even you, Professor?"], [:n, "Even me! Ho ho!"]],
        [[:p, "Happy InTheLight Day, Professor!"], [:n, "Happy InTheLight Day! Have you said happy birthday yet?"]]
      ],
      any: [
        [[:n, "It's InTheLight's birthday today!"], [:p, "Happy birthday, InTheLight!"]],
        [[:p, "Did you know it's InTheLight's birthday?"], [:n, "The one who made everything? Happy birthday!"]],
        [[:n, "Somebody said there's cake in chat for InTheLight's birthday."], [:p, "Cake!"]],
        [[:n, "Happy InTheLight Day!"], [:p, "Happy InTheLight Day!"]]
      ]
    },
    july4: {
      oak: [
        [[:n, "Happy Fourth, {1}! Electrode make excellent fireworks. Very loud."], [:p, "Is that safe?"], [:n, "...For science!"]]
      ],
      kurt: [
        [[:n, "Happy Fourth! I'm carving a Ball that sparkles."], [:p, "Like a sparkler?"], [:n, "Like a sparkler. Don't throw it at anything."]]
      ],
      any: [
        [[:n, "Happy Fourth of July!"], [:p, "Happy Fourth!"]],
        [[:p, "Going to see the fireworks tonight?"], [:n, "Wouldn't miss it!"]],
        [[:n, "My Electrode keeps trying to join the fireworks."], [:p, "Hold it back!"]],
        [[:n, "Barbecue at the lake! Bring your Pokemon!"], [:p, "Sounds fun!"]]
      ]
    }
  }

  # _INTL: player "hi"s: holiday => [greetings ({u} them)], [replies]
  GREETS = {
    christmas:    [["merry christmas {u}!", "merry xmas {u}", "ho ho ho {u}!", "happy holidays {u}!", "{u}! merry christmas"],
                   ["merry christmas!", "merry xmas!", "u too!", "happy holidays!", "ho ho ho!"]],
    countdown:    [["{d} days till christmas {u}!", "hey {u}! almost christmas", "{u}! u done shopping?"],
                   ["{d} more days!", "cant wait!", "almost there!", "not even close lol"]],
    thanksgiving: [["happy thanksgiving {u}!", "{u}! happy turkey day", "gobble gobble {u}"],
                   ["happy thanksgiving!", "u too!", "so full rn", "gobble gobble"]],
    halloween:    [["happy halloween {u}!", "boo! {u}", "trick or treat {u}!", "{u}! spooky night", "nice costume {u}"],
                   ["happy halloween!", "AAH", "boo!", "trick or treat!", "its not a costume"]],
    easter:       [["happy easter {u}!", "{u}! found any eggs?", "hoppy easter {u}"],
                   ["happy easter!", "u too!", "just a voltorb lol"]],
    aprilfools:   [["{u} ur shoe is untied", "{u}! shiny behind u!", "{u} u got banned lol", "{u} ur pokemon fainted"],
                   ["april fools?", "nice try", "...where", "not falling for it", "WHAT. oh. april fools"]],
    birthday:     [["{u}! its inthelights birthday!", "happy inthelight day {u}!", "{u} say happy bday to inthelight"],
                   ["happy birthday inthelight!", "happy inthelight day!", "hbd inthelight!"]],
    july4:        [["happy 4th {u}!", "{u}! fireworks tonight?", "happy fourth {u}"],
                   ["happy 4th!", "u too!", "front row for the fireworks!"]]
  }
  # _INTL: meeting a mod (any day): their name => hellos ({u} them)
  MODS = [
    [/\Atsune/i,    ["its {u}!! hi tsune", "tsune! the legend", "hey tsune :)", "omg tsune hi"]],
    [/deltaray/i,   ["{u}! dont ban me lol", "hey deltaray!", "deltaray hi!! im being good", "its deltaray o/"]],
    [/plip/i,       ["plip! tell me a dad joke", "hey plip!", "its plip the fox dad!", "plip o/"]],
    [/apinhos/i,    ["apinhos!! oi!", "hey apinhos!", "its {u}! hi!", "oi apinhos :)"]]
  ]

  @recent = Hash.new { |h, k| h[k] = [] }
  class << self
    # {d}: days to go ("1 day", not "1 days")
    def fill(text, h)
      n = (h && h[:days]).to_i
      text = text.gsub(/\{d\}( more)? days/) { "{d}#{$1} day" } if n == 1
      text.gsub("{d}", n.to_s)
    end

    # a fresh pick from pool (none again until half of it has played)
    def fresh_pick(pool, seen_key)
      seen = @recent[seen_key]
      fresh = pool.reject { |c| seen.include?(c.object_id) }
      fresh = pool if fresh.empty?
      pick = fresh.sample
      seen << pick.object_id
      seen.shift while seen.length > pool.length / 2
      pick
    end

    # a World Chatter chat for this group today (nil: its usual chats)
    # (someone with holiday chats of their own also says the everyone ones)
    def chat_for(key, also = nil)
      h = today or return nil
      return nil unless key == :holiday || rand < CHAT_CHANCE
      day = CHATS[h[:key]] or return nil
      pool = (key != :any && day[key]) || []
      pool += day[also] || [] if also && also != key
      pool += day[:any] || []
      return nil if pool.empty?
      # translated first ({d} is in the translation too), then the days filled in
      fresh_pick(pool, [h[:key], key]).map { |who, line| [who, fill(_INTL(line), h)] }
    end

    # a holiday: someone who has something to say (a Show Text) chats too
    def anyone?(ev)
      return false unless today
      name = ev.character_name.to_s
      return false if name.empty? || name =~ /\A(object|obj_|!|\$)/i
      (ev.list || []).any? { |c| c.code == 101 }
    rescue StandardError
      false
    end

    def mod?(name) = MODS.find { |re, _| name.to_s =~ re }

    # a "hi" to name (nil: the usual)
    def greet(name)
      if (m = mod?(name)) && rand < MOD_CHANCE
        return m[1].sample
      end
      h = today or return nil
      return nil unless rand < GREET_CHANCE && GREETS[h[:key]] && !GREETS[h[:key]][0].empty?
      fill(fresh_pick(GREETS[h[:key]][0], [h[:key], :greet]), h)
    end

    def reply(_name)
      h = today or return nil
      return nil unless rand < GREET_CHANCE && GREETS[h[:key]] && !GREETS[h[:key]][1].empty?
      fill(fresh_pick(GREETS[h[:key]][1], [h[:key], :reply]), h)
    end
  end
end
