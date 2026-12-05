#===============================================================================
# Player Bubbles — little speech bubbles between players (all in this game:
# every game picks its own random lines, nothing goes to the server). Makes
# online players chat the way Minigame Jack does (14 Minigame Jack), so he
# blends in.
#   - another player comes within GREET_RANGE tiles (even running by): "hi
#     <name>" over one of you, often a "hey" back over the other. Once per
#     player per GREET_AGAIN seconds
#   - you start a Game Corner machine / minigame: a line over you ("Here we
#     go"; the same one again soon after: "Again", "..."; the Rhythm Game: "I
#     feel the beat"...)
#   - another player standing at a machine a while: a line over them now and
#     then (it looks like they're playing)
# Not for the people of the world (only Jack talks to them).
#===============================================================================
module PlayerBubbles
  GREET_RANGE   = 4
  GREET_AGAIN   = 600      # seconds
  REPLY_CHANCE  = 70       # %
  AGAIN_WITHIN  = 180      # seconds: the same machine again = "Again"
  PEER_PLAY_MIN = 25       # seconds between a player-at-a-machine line
  PEER_PLAY_MAX = 80
  SCAN_FRAMES   = 12

  GREET = ["hi {u}", "hey {u}!", "yo {u}", "sup {u}", "{u}!", "oh hey {u}", "hiya {u}", "whats up {u}",
           "heyy {u}", "hello {u}", "ayy {u}", "{u} :)", "oh its {u}", "howdy {u}", "yo yo {u}", "hey there {u}",
           "{u}! hi", "whats good {u}", "o/ {u}", "hey hey {u}"]
  REPLY = ["hey!", "hi!", "yo", "sup", "hey {u}", "hi {u}!", "o/", "heyy", "oh hi", ":)", "yo {u}", "hello!",
           "whats up", "hiya", "hey hey", "ayy"]
  START = { slots:   ["Here we go", "feeling lucky", "come on 777", "one spin...", "lets do this", "big money",
                      "ok focus", "this is the one", "daddy needs coins", "dont fail me now"],
            jackpot: ["jackpot time", "red 777 pls", "the big one", "come on legendary", "here we go again"],
            cards:   ["need that holo", "deck time", "card slots lets go"],
            pinball: ["flipper time", "dont drain dont drain", "high score incoming"],
            mining:  ["time to dig", "something shiny in here...", "dig dig dig"],
            voltorb: ["no voltorbs pls", "careful now...", "flip time"],
            tower:   ["defend the tower!", "wave 1 lets go"],
            rhythm:  ["I feel the beat", "my jam", "lets dance", "ok fingers ready", "drop the beat", "music time"],
            stadium: ["stadium time!", "lets battle"],
            poker:   ["poker face", "all in? maybe", "deal me in"],
            blackjack: ["hit me", "blackjack time", "dealer is going down"],
            lazor:   ["lazor ball!!", "pew pew", "lets go team"] }
  AGAIN = ["Again", "...", "again!", "one more", "ugh. again", "ok last one", "run it back", "one more time",
           "...again", "this time for sure", "*sigh*", "come onnn"]
  # after a hello, now and then a little chat: :a me, :b them (each game picks
  # its own, like the hellos). The last one is a story
  CHAT_CHANCE = 30         # %
  PEER_CHATS = [
    [[:a, "where u headed"], [:b, "goldenrod"], [:a, "game corner?"], [:b, "...maybe"]],
    [[:b, "nice team"], [:a, "thx! took forever"], [:b, "worth it"]],
    [[:a, "u see the auction?"], [:b, "an npc outbid me AGAIN"], [:a, "same lol"]],
    [[:b, "any blood bosses out?"], [:a, "dont jinx it"]],
    [[:a, "u doing the tourney?"], [:b, "if my team survives"], [:a, "good luck"]],
    [[:b, "watch out, ghost guy is around"], [:a, "he scared me last time"], [:b, "he scares everyone"]],
    [[:a, "trade later?"], [:b, "what u got"], [:a, "a lot of rattata"], [:b, "...pass"]],
    [[:b, "u got any potions"], [:a, "1"], [:b, "...keep it"]],
    [[:a, "this fog is crazy"], [:b, "listen to the radio"], [:a, "the professor show?"], [:b, "ya"]],
    [[:b, "lol nice outfit"], [:a, "ty its new"], [:b, "fire"]],
    [[:a, "beat the battle tower yet"], [:b, "lost on 6"], [:a, "6 is the worst"]],
    [[:b, "i saw minigame jack lose like 500 coins"], [:a, "classic jack"]],
    [[:a, "hows ur dex"], [:b, "almost done"], [:a, "flex"]],
    [[:b, "the ghost girl winked at me"], [:a, "ghost guy is gonna haunt u"], [:b, "worth it"]],
    [[:a, "lazor ball later?"], [:b, "im in"], [:a, "bet"]],
    [[:b, "where do u find dratini"], [:a, "dragons den"], [:b, "ty!"]],
    [[:a, "i just caught a shiny!!"], [:b, "NO WAY"], [:a, "jk its a normal pidgey"], [:b, "..."]],
    [[:b, "afk for a sec"], [:a, "k"]],
    [[:a, "brb gotta heal"], [:b, "same"], [:a, "race u to the center"]],
    [[:b, "gg on the last battle"], [:a, "gg! that was close"], [:b, "rematch soon"]],
    # the story
    [[:a, "ok dont laugh"], [:b, "what"], [:a, "i went to the burned tower at night"], [:b, "why would u do that"],
     [:a, "something whispered my name"], [:b, "ghost guy?"], [:a, "it said '... wanna buy a door?'"], [:b, "LOL it was him"],
     [:a, "i bought the door"], [:b, "WHY"], [:a, "it was a really good door"]]
  ]
  MACHINE_SCRIPT = { "pbSlotMachine" => :slots, "pbJackpotMachine" => :jackpot, "pbCardSlots" => :cards,
                     "pbPokemonPinballRS" => :pinball, "pbPokemonPinball" => :pinball, "pbMiningGame" => :mining, "pbVoltorbFlip" => :voltorb,
                     "pbTowerDefense" => :tower, "pbRhythmGame" => :rhythm, "pbPokemonStadium" => :stadium,
                     "pbPokePoker" => :poker, "pbBlackjack" => :blackjack, "pbLazorBall" => :lazor }

  @bubbles  = []
  @queue    = []         # [[at, character, text], ...]
  @greeted  = {}         # username (lower case) => uptime
  @at_since = {}         # username => [x, y, since, next_line_at]
  @machines = nil        # [map_id, { [x, y] => kind }]
  @last     = nil        # [kind, uptime] my last machine

  class << self
    def me; NetworkAuth.username.to_s rescue ""; end
    def jack?(name); defined?(JACK_NAME) && name.to_s.casecmp?(JACK_NAME); end

    def say(char, text, delay = 0, life = nil)
      return unless char && defined?(JackBubble)
      t = System.uptime + delay
      JackBubble.pieces(text).each do |piece|
        l = life || JackBubble.life_for(piece)
        @queue << [t, char, piece, l]
        t += l
      end
    end

    def fill(text, u); text.gsub("{u}", u.to_s); end

    # a "hi" to u / a reply to u: a holiday's or a mod's now and then (20 Holidays)
    def greet_line(u)
      (defined?(Holidays) && (Holidays.greet(u) rescue nil)) || GREET.sample
    end

    def reply_line(u)
      (defined?(Holidays) && (Holidays.reply(u) rescue nil)) || REPLY.sample
    end

    # the players drawn on this map: { name => character }
    def peers
      h = NetworkOverworld.instance_variable_get(:@peers) || {}
      out = {}
      h.each { |u, p| c = p[":char_obj"]; out[u.to_s] = c if c && c.map == $game_map }
      out
    rescue
      {}
    end

    # where this map's machines are: { [x, y] => kind } (their events' scripts)
    def machines
      return @machines[1] if @machines && @machines[0] == $game_map.map_id
      spots = {}
      $game_map.events.each_value do |e|
        list = e.list || []
        text = list.select { |c| [355, 655, 111].include?(c.code) }.map { |c| c.parameters.grep(String).join(" ") }.join(" ")
        kind = MACHINE_SCRIPT.find { |k, _| text.include?(k) }&.last
        spots[[e.x, e.y]] = kind if kind
      end
      @machines = [$game_map.map_id, spots]
      spots
    end

    def scan
      now = System.uptime
      ps  = peers
      mine = me
      ps.each do |name, c|
        # greetings: someone close, even running by
        key = name.downcase
        if (c.x - $game_player.x).abs + (c.y - $game_player.y).abs <= GREET_RANGE &&
           now - (@greeted[key] || -GREET_AGAIN) >= GREET_AGAIN && !$game_player.transparent
          @greeted[key] = now
          if rand(2) == 0
            say($game_player, fill(greet_line(name), name))
            say(c, fill(reply_line(mine), mine), 1.4) if rand(100) < REPLY_CHANCE
          else
            say(c, fill(greet_line(mine), mine))
            say($game_player, fill(reply_line(name), name), 1.4) if rand(100) < REPLY_CHANCE
          end
          chat_with(c) if !jack?(name) && rand(100) < CHAT_CHANCE
        end
        next if jack?(name)      # (he has his own lines)
        # someone standing at a machine a while: playing, now and then a line
        kind = machine_next_to(c)
        st = @at_since[name]
        if !kind
          @at_since.delete(name)
        elsif !st || st[0] != c.x || st[1] != c.y
          @at_since[name] = [c.x, c.y, now, now + rand(8..20)]
        elsif now >= st[3]
          st[3] = now + rand(PEER_PLAY_MIN..PEER_PLAY_MAX)
          say(c, (rand(3) == 0 ? START[kind] : AGAIN).sample)
        end
      end
    end

    # a little chat after the hello: one line after another, over each of you
    def chat_with(c)
      t = 5.6                  # after the hello and its reply (each up to 4.1s)
      PEER_CHATS.sample.each do |who, text|
        say(who == :a ? $game_player : c, text, t)
        t += JackBubble.pieces(text).sum { |p| JackBubble.life_for(p) } + 0.3
      end
    end

    def machine_next_to(c)
      dx, dy = { 2 => [0, 1], 4 => [-1, 0], 6 => [1, 0], 8 => [0, -1] }[c.direction] || [0, 1]
      machines[[c.x + dx, c.y + dy]]
    end

    # I'm starting a machine: a line over me, a moment before it opens
    def starting(kind)
      return unless $scene.is_a?(Scene_Map) && defined?(JackBubble)
      now = System.uptime
      text = @last && @last[0] == kind && now - @last[1] < AGAIN_WITHIN ? AGAIN.sample : START[kind].sample
      @last = [kind, now]
      b = JackBubble.new($game_player, JackBubble.pieces(text).first, 1.2)
      until b.disposed? || System.uptime - now > 0.8
        Graphics.update
        Input.update
        b.update
      end
      b.dispose
    end

    def update
      unless $scene.is_a?(Scene_Map)
        @bubbles.each(&:dispose)
        @bubbles.clear
        @queue.clear
        return
      end
      return unless defined?(JackBubble)
      if Graphics.frame_count % SCAN_FRAMES == 0 && NetworkClient.connected?
        begin
          scan
        rescue StandardError => e
          echoln("[PlayerBubbles] #{e.message}") if $DEBUG
        end
      end
      now = System.uptime
      due, @queue = @queue.partition { |q| q[0] <= now }   # (a chat's later lines wait; a new hello doesn't)
      here = due.any? { |q| q[1] != $game_player } ? peers.values : []
      due.each do |q|
        next if q[1] != $game_player && !here.include?(q[1])   # they left: their side of the chat goes too
        @bubbles << JackBubble.new(q[1], q[2], q[3])
      end
      @bubbles.each(&:update)
      @bubbles.reject!(&:disposed?)
    end

    # the machines: wrapped once everything is loaded
    def install
      return if @installed
      @installed = true
      MACHINE_SCRIPT.each do |meth, kind|
        next unless Object.private_method_defined?(meth) || Object.method_defined?(meth)
        orig = :"_player_bubbles_#{meth}"
        next if Object.private_method_defined?(orig) || Object.method_defined?(orig)
        Object.class_eval do
          alias_method orig, meth
          define_method(meth) do |*args, &blk|
            begin
              PlayerBubbles.starting(kind)
            rescue StandardError
              nil
            end
            send(orig, *args, &blk)
          end
          private meth
        end
      end
    end
  end
end

EventHandlers.add(:on_frame_update, :player_bubbles, proc { PlayerBubbles.install; PlayerBubbles.update })
