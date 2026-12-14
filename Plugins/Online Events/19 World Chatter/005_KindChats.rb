# World Chatter: a kind word now and then. The server tells only this player's
# game (chatter_mood { secs }) for a while; until then, once in a while (about
# 1 in 10-20 of the chats) someone nearby has something gentle to say instead,
# and anyone who has something to say (a Show Text) might stop for one too.
# Nobody else sees it: the bubbles are only on this screen. Nothing is saved.
# Same format: [:n | :p, "line"]  {1} = player name.
module WorldChatter
  KIND_MAX_SECS = 24 * 60 * 60
  KIND_ANY      = { key: :kind, who: [], if: -> { true }, chance: 0.07 }

  # _INTL: KIND_CHATS
  KIND_CHATS = [
    [[:n, "Hey, {1}. Rough day? You look like you could use a break."], [:p, "Is it that obvious?"], [:n, "Only a little. Take it easy, okay?"]],
    [[:n, "Sorry you're having a hard day. It'll pass. They always do."]],
    [[:n, "Whatever's going on, {1}, you don't have to carry it all at once."], [:p, "...Thanks."]],
    [[:n, "Here, sit for a second. The world can wait."], [:p, "Just a second."], [:n, "Take two. I won't tell anyone."]],
    [[:n, "Bad days don't last, {1}. Good trainers do."]],
    [[:n, "You okay? You seem a little down today."], [:p, "It's been a day."], [:n, "Then I hope tomorrow is a better one."]],
    [[:n, "My grandma used to say: when it rains, the berries grow sweeter."], [:p, "I like that."]],
    [[:n, "Your Pokémon are looking at you like you're the best thing in the world."], [:p, "...Yeah?"], [:n, "Yeah. Because you are, to them."]],
    [[:n, "Hey. Whatever happened today, I'm glad you're here."]],
    [[:n, "Go easy on yourself, {1}. You're doing better than you think."], [:p, "I'll try."]],
    [[:n, "Want to hear something nice? Somebody out there is rooting for you."], [:p, "Who?"], [:n, "Me, for one."]],
    [[:n, "If today was tough, a warm drink and a long nap can work wonders."], [:p, "Doctor's orders?"], [:n, "Townsperson's orders."]],
    [[:n, "Sorry today's been rough. Tomorrow's a fresh map."]],
    [[:n, "It's okay to have an off day. Even Legendaries take naps."], [:p, "Ha. Thanks."]],
    # the Game Corner
    [[:n, "Rough day, huh? Me too. Let's just watch the reels spin for a bit."], [:p, "Sounds nice."]],
    [[:n, "Forget the coins today, {1}. Some days you just need the lights and the noise."], [:p, "...Yeah."]],
    [[:n, "You look like you need a win. Not the coin kind. The day kind."], [:p, "I really do."], [:n, "It's coming. I can feel it."]],
    [[:n, "Here, the stool next to me's free. Bad days go better with company."], [:p, "Thanks."]],
    [[:n, "Sorry you're having a hard day, {1}. Want to spin one together? For luck."], [:p, "Sure. For luck."]],
    [[:n, "Even when the machines are cold, this place is warm. Stay a while."]]
  ]
  KIND_GC = KIND_CHATS.length - 6     # the last six: Game Corner ones

  @kind_until = 0

  class << self
    # chatter_mood (server): for secs from now, now and then a kind word
    def mood(d)
      secs = (d.is_a?(Hash) ? d["secs"] || d[:secs] : 0).to_i.clamp(0, KIND_MAX_SECS)
      @kind_until = Time.now.to_i + secs
    end

    def kind? = Time.now.to_i < @kind_until.to_i

    def kind_chat(gc)
      # the Game Corner: mostly its own, sometimes any
      pool = gc && rand < 0.6 ? KIND_CHATS[KIND_GC..] : KIND_CHATS[0, KIND_GC]
      chat = (pool - @recent[:kind]).sample || pool.sample
      @recent[:kind] << chat
      @recent[:kind].shift while @recent[:kind].length > 6
      chat
    end

    alias kind_group_for group_for
    def group_for(ev)
      g = kind_group_for(ev)
      return g if g || !kind?
      return nil if defined?(Game_PokeEvent) && ev.is_a?(Game_PokeEvent)
      name = ev.character_name.to_s
      return nil if name.empty? || name =~ /\A(object|obj_|!|\$)/i
      (ev.list || []).any? { |c| c.code == 101 } ? KIND_ANY : nil
    rescue StandardError
      nil
    end

    alias kind_pick pick
    def pick(g)
      if kind?
        return kind_chat(false) if g[:key] == :kind
        return kind_chat(g[:also] == :gamecorner) if g[:cast].nil? && rand < 1.0 / (10 + rand(11))
      end
      kind_pick(g)
    end
  end
end

NetworkClient.on("chatter_mood") { |d| WorldChatter.mood(d) } if defined?(NetworkClient)
