#===============================================================================
# Minigame Jack ("JACK101") — the games' side (server: handlers/jack.js,
# his chat: handlers/jack_chat.js)
#
# The server sends him like any other player (player_arrived / player_moved /
# map_peers: 005_NetworkOverworld.rb draws him, name tag, skin, follower and
# all). This adds what a real player's game would show of him:
#   - he's solid: you can't walk through him (sitting at a slot machine, he
#     holds the chair)
#   - talking to him does nothing (he's a player). His chat name chip's
#     Battle: the server mostly lets it time out, now and then he accepts and
#     you battle his team here (no black out)
#   - jack_fx from the server, for whoever's on his map:
#       battle  he stopped in the grass: "!" (he's battling something)
#       play    a reaction at the machine he's playing
#       fish    a bite at the Lake of Rage
#       talk    a short chat over his and a gym leader's / the Day-Care
#               couple's heads (picked here, from the server's seed)
#===============================================================================
JACK_NAME          = "JACK101"

module MinigameJack
  @info    = nil      # { "team" => [[species, level]], "skin" => id, "online" => bool }
  @bubbles = []
  @talks   = []       # [[at (uptime), character, text], ...] waiting their turn

  LEADER_LINES = {
    "Falkner" => "my birds are fired up today", "Bugsy" => "found a rare bug this morning!",
    "Whitney" => "dont make me cry again lol", "Jasmine" => "the lighthouse is doing better",
    "Morty" => "i saw something spooky last night", "Chuck" => "just did 100 pushups",
    "Pryce" => "cold one today huh", "Clair" => "dragons only, make it quick",
    "Blue" => "smell ya later lol", "Brock" => "rock solid as always",
    "Misty" => "wanna go for a swim?", "Sabrina" => "i knew you were coming",
    "Erika" => "the flowers bloomed today", "LtSurge" => "zap! hah!",
    "Janine" => "you didnt see me", "Blaine" => "hot enough for ya?"
  }
  LEADER_TALKS = [
    [[:jack, "hey {L}!"], [:npc, "oh hey jack"], [:jack, "hows your day?"], [:npc, "{T}"], [:jack, "lol nice"], [:npc, "come battle sometime"], [:jack, "maybe one day"]],
    [[:jack, "yo {L}"], [:npc, "jack! back again?"], [:jack, "just saying hi"], [:npc, "{T}"], [:jack, "haha"], [:npc, "see ya around"]],
    [[:jack, "sup {L}"], [:npc, "hey hey"], [:jack, "busy day?"], [:npc, "tons of challengers"], [:npc, "{T}"], [:jack, "good luck lol"]],
    [[:jack, "hi {L}"], [:npc, "oh, hello!"], [:jack, "hows the gym?"], [:npc, "{T}"], [:jack, "cool cool"], [:npc, "take care jack"]]
  ]
  LADY_TALKS = [
    [[:jack, "hey there :)"], [:npc, "oh! hello young man"], [:jack, "you look nice today"], [:npc, "oh stop it you"], [:jack, "hows the pokemon?"], [:npc, "happy as can be!"], [:npc, "my husbands right outside..."], [:jack, "lol right right"]],
    [[:jack, "hiii"], [:npc, "jack! you again"], [:jack, "couldnt stay away"], [:npc, "youre such a charmer"], [:jack, "any eggs?"], [:npc, "ask my husband dear"]],
    [[:jack, "hey gorgeous"], [:npc, "oh my!"], [:jack, "the day care looks great"], [:npc, "why thank you"], [:npc, "dont let him hear you lol"]]
  ]
  MAN_TALKS = [
    [[:jack, "hey old timer"], [:npc, "oh hey there sonny"], [:jack, "any eggs today?"], [:npc, "not yet, check back later"], [:jack, "will do"], [:npc, "take care now"]],
    [[:jack, "hows it going"], [:npc, "cant complain"], [:jack, "nice weather huh"], [:npc, "good day for walking"], [:jack, "for sure"]],
    [[:jack, "yo!"], [:npc, "well hello"], [:jack, "the pokemon doing ok?"], [:npc, "theyre getting along great"], [:jack, "nice"]]
  ]
  PLAY_LINES = ["...", "cmon!", "ugh", "+30", "nice!", "so close", "!", "again"]
  FISH_LINES = ["!", "got one!", "it got away...", "big one!", "lol a magikarp"]

  class << self
    attr_accessor :info

    def char; NetworkOverworld.peer_char(JACK_NAME) rescue nil; end

    # his tile on this map, or nil
    def spot
      return nil unless $PokemonSystem && $PokemonSystem.show_online_players == 0
      NetworkOverworld.peer_spot(JACK_NAME) rescue nil
    end

    def here_at?(x, y)
      s = spot
      s && s[0] == x && s[1] == y
    end

    #---------------------------------------------------------------------------
    # Effects
    #---------------------------------------------------------------------------
    def fx(d)
      c = char or return
      case d["kind"]
      when "battle"
        c.animation_id = Settings::EXCLAMATION_ANIMATION_ID
      when "play"
        bubble(c, PLAY_LINES.sample) if rand(3) == 0
      when "fish"
        c.animation_id = Settings::EXCLAMATION_ANIMATION_ID
        bubble(c, FISH_LINES.sample, 1.2)
      when "talk"
        talk(c, d)
      when "convo"
        convo(c, d)
      end
    end

    # a chat from the server (handlers/jack_banter.js): [[who, text]...], who
    # j: him, n: the person at d["npc"] on this map, g: the Ghost Guy. Each
    # bubble stays up about as long as it takes to read
    def convo(c, d)
      xy  = d["npc"]
      npc = xy && find_person(xy[0].to_i, xy[1].to_i)
      ghost = (GhostTrainer.instance_variable_get(:@char) rescue nil)
      lines = Array(d["lines"])
      # someone who isn't here (walked off, the Ghost Guy not on this map): no
      # half a conversation, nothing
      return if lines.any? { |who, _| who == "n" } && !npc
      return if lines.any? { |who, _| who == "g" } && !(ghost && ghost.map == $game_map)
      # gg: the Ghost Girl (09 Ghost Trainer/003_GhostGirl.rb)
      girl = defined?(GhostGirl) ? (GhostGirl.instance_variable_get(:@char) rescue nil) : nil
      return if lines.any? { |who, _| who == "gg" } && !(girl && girl.map == $game_map)
      # b: a second person (a couple's other half, at npc2; server jack_banter.js COUPLES)
      xy2  = d["npc2"]
      npc2 = xy2 && find_person(xy2[0].to_i, xy2[1].to_i, npc)
      return if lines.any? { |who, _| who == "b" } && !npc2
      t = System.uptime + 0.3
      lines.each do |who, text|
        target = case who
                 when "n" then npc
                 when "b" then npc2
                 when "g" then ghost
                 when "gg" then girl
                 else c
                 end
        next unless target
        JackBubble.pieces(text).each do |piece|
          life = JackBubble.life_for(piece)
          @talks << [t, target, piece, life]
          t += life
        end
      end
    end

    # the person at (x, y), or the one nearest it (within 3 tiles: they walk
    # around) that has a sprite and is showing; not_ev: someone else already
    # in the conversation (a couple stands side by side)
    def find_person(x, y, not_ev = nil)
      best = nil
      bd = 4
      $game_map.events.each_value do |e|
        next if e.equal?(not_ev)
        next if e.character_name.to_s.empty? || e.transparent || e.opacity == 0
        d = (e.x - x).abs + (e.y - y).abs
        if d < bd
          best = e
          bd = d
        end
      end
      best
    end

    def talk(c, d)
      npc_xy = d["npc"] || []
      npc = $game_map.events.values.find { |e| e.x == npc_xy[0].to_i && e.y == npc_xy[1].to_i }
      return unless npc
      rng = Random.new(d["seed"].to_i)
      script = case d["with"]
               when "leader"       then LEADER_TALKS[rng.rand(LEADER_TALKS.length)]
               when "daycare_lady" then LADY_TALKS[rng.rand(LADY_TALKS.length)]
               else                     MAN_TALKS[rng.rand(MAN_TALKS.length)]
               end
      name  = d["name"].to_s
      topic = LEADER_LINES[name] || "pretty good, cant complain"
      shown = name.sub(/\ALtSurge\z/, "Surge")
      t = System.uptime + 0.8
      script.each do |who, text|
        text = text.gsub("{L}", shown).gsub("{T}", topic)
        JackBubble.pieces(text).each do |piece|
          @talks << [t, who == :jack ? c : npc, piece, JackBubble.life_for(piece)]
          t += [JackBubble.life_for(piece), 1.9].max
        end
      end
    end

    def bubble(c, text, life = 2.2)
      first, *rest = JackBubble.pieces(text)
      @bubbles << JackBubble.new(c, first, life)
      t = System.uptime + life
      rest.each { |piece| @talks << [t, c, piece, JackBubble.life_for(piece)]; t += JackBubble.life_for(piece) }
    end

    def update
      unless $scene.is_a?(Scene_Map)
        @bubbles.each(&:dispose)
        @bubbles.clear
        @talks.clear
        return
      end
      now = System.uptime
      (c = char) && c.instance_variable_set(:@jack_walk, true)
      while (t = @talks.first) && t[0] <= now
        @talks.shift
        bubble(t[1], t[2], t[3] || 1.8)
      end
      @bubbles.each(&:update)
      @bubbles.reject!(&:disposed?)
    end

    #---------------------------------------------------------------------------
    # Talking to him
    #---------------------------------------------------------------------------
    def team
      (@info && @info["team"] || []).map { |s, l| [s.to_s.to_sym, l.to_i] }
                                   .select { |s, l| GameData::Species.exists?(s) && l.between?(1, 100) }
    end

    # a battle request to him (his chat name chip, or the game's own menu):
    # what NetworkBattle.request_battle does for a player, with the server's
    # jack_challenge.js answering for him (usually not at all)
    def request_battle(target, size)
      if size == "double" && $player.able_pokemon_count < 2
        pbMessage(_INTL("You need at least 2 able Pokémon in your party for a Double battle."))
        return
      end
      pending = nil
      cbs = [["battle_pending", NetworkClient.on("battle_pending") { |_d| pending = :ok }],
             ["battle_error",   NetworkClient.on("battle_error")   { |d| pending = d["message"].to_s }]]
      NetworkClient.send_msg({ action: "jack_challenge", size: size })
      200.times { Graphics.update; Input.update; NetworkClient.update; break if pending }
      cbs.each { |ev, cb| NetworkClient.remove(ev, cb) }
      unless pending == :ok
        pbMessage(_INTL(pending.is_a?(String) ? pending : "No response from server."))
        return
      end
      accepted = false
      reason   = nil
      cbs = [["jack_battle_accept", NetworkClient.on("jack_battle_accept") { |_d| accepted = true }],
             ["battle_ended",       NetworkClient.on("battle_ended")       { |d| reason = d["reason"].to_s }]]
      timed_out = true
      1800.times do
        Graphics.update; Input.update; NetworkClient.update
        if accepted || reason; timed_out = false; break; end
        if Input.trigger?(Input::BACK)
          reason = "You cancelled"; timed_out = false; break
        end
      end
      cbs.each { |ev, cb| NetworkClient.remove(ev, cb) }
      unless accepted
        pbMessage(_INTL(timed_out ? "{1} did not respond." : "Battle cancelled: {1}",
                        timed_out ? target : (reason || "Unknown")))
        return
      end
      battle(size)
    end

    # his team, played by the AI, link-battle rules (as Online AI Opponents):
    # a copy of your party, no Exp. or money, losing doesn't black you out
    def battle(size = "single")
      party = team.first(6)
      if party.empty?
        pbMessage(_INTL("Could not load {1}'s team data.", JACK_NAME))
        return
      end
      meta = GameData::PlayerMetadata.try_get(@info["skin"].to_i) || GameData::PlayerMetadata.try_get(1)
      tt = meta&.trainer_type
      tt = :POKEMONTRAINER_Ethan unless tt && GameData::TrainerType.exists?(tt)
      trainer = NPCTrainer.new(JACK_NAME, tt)
      trainer.party = party.map { |s, l| Pokemon.new(s, l, trainer) }
      trainer.lose_text = "gg"
      size = "single" if size == "double" && trainer.party.length < 2
      player_trainers, ally_items, player_party, party_starts =
        BattleCreationHelperMethods.set_up_player_trainers(trainer.party)
      player_party = player_party.map { |p| p ? Marshal.load(Marshal.dump(p)) : nil }
      scene  = BattleCreationHelperMethods.create_battle_scene
      b = Battle.new(scene, player_party, trainer.party, player_trainers, [trainer])
      b.party1starts   = party_starts
      b.party2starts   = [0]
      b.ally_items     = ally_items
      b.items          = []
      b.internalBattle = true
      setBattleRule(size == "double" ? "double" : "single") if $game_temp.battle_rules["size"].nil?
      BattleCreationHelperMethods.prepare_battle(b)
      b.expGain   = false
      b.moneyGain = false
      b.canLose   = true
      $game_temp.clear_battle_rules
      bgm = pbGetTrainerBattleBGM([trainer])
      pbBattleAnimation(bgm, 1, [trainer]) { pbSceneStandby { b.pbStartBattle } }
    end

    # a bracket tournament match against him (tourney_battle_start opp_ai):
    # played here against his team (the AI), with the tournament's rules (a
    # copy of your party, neutral weather / terrain), then reported like any
    # match: for both sides, since his side has no game
    def tourney_battle(data)
      battle_id = data["battle_id"]
      srand(data["seed"].to_i)
      tt = data["opp_sprite"].to_s.to_sym
      tt = :POKEMONTRAINER_Ethan unless GameData::TrainerType.exists?(tt)
      trainer = NPCTrainer.new(data["opp_name"] || JACK_NAME, tt)
      trainer.party = Array(data["opp_team"]).filter_map do |d|
        s = d["species"].to_s.to_sym
        next unless GameData::Species.exists?(s)
        Pokemon.new(s, d["level"].to_i.clamp(1, 100), trainer)
      end
      trainer.lose_text = "gg"
      if trainer.party.empty?
        NetworkTourney._send({ action: "tourney_result", battle_id: battle_id, winner: NetworkAuth.username,
                               pokemon_remaining: 1, total_hp: 1 })
        return
      end
      player_trainers, ally_items, player_party, party_starts =
        BattleCreationHelperMethods.set_up_player_trainers(trainer.party)
      player_party = player_party.map { |p| p ? Marshal.load(Marshal.dump(p)) : nil }
      scene = BattleCreationHelperMethods.create_battle_scene
      b = Battle.new(scene, player_party, trainer.party, player_trainers, [trainer])
      b.party1starts   = party_starts
      b.party2starts   = [0]
      b.ally_items     = ally_items
      b.items          = []
      b.internalBattle = true
      setBattleRule("single") if $game_temp.battle_rules["size"].nil?
      setBattleRule("weather", :None)     if $game_temp.battle_rules["defaultWeather"].nil?
      setBattleRule("terrain", :None)     if $game_temp.battle_rules["defaultTerrain"].nil?
      setBattleRule("environment", :None) if $game_temp.battle_rules["environment"].nil?
      BattleCreationHelperMethods.prepare_battle(b)
      b.expGain     = false
      b.moneyGain   = false
      b.canLose     = true
      b.switchStyle = false
      $game_temp.clear_battle_rules
      bgm = pbGetTrainerBattleBGM([trainer])
      pbBattleAnimation(bgm, 1, [trainer]) { pbSceneStandby { b.pbStartBattle } }
      left = b.pbParty(0).compact.reject(&:fainted?)
      NetworkTourney._send({ action: "tourney_result", battle_id: battle_id,
                             winner: b.decision == 1 ? NetworkAuth.username : trainer.name,
                             pokemon_remaining: left.length, total_hp: left.sum(&:hp) })
    end

    # (installed once everything's loaded: Online AI Opponents wraps it too)
    def install_hooks
      return if @hooked
      @hooked = true
      # (tournament matches against him: NetworkTourney._run_ai_battle, 020_NetworkTourney.rb)
      class << NetworkBattle
        alias jack_request_battle request_battle
        def request_battle(target_username = nil, size = "single")
          if NetworkAuth.logged_in? && target_username.to_s.casecmp?(JACK_NAME)
            return MinigameJack.request_battle(JACK_NAME, size)
          end
          jack_request_battle(target_username, size)
        end
      end
    end
  end
end

#===============================================================================
# A short line over someone's head
#===============================================================================
class JackBubble
  LINE_W    = 150     # px a line (about 5 words)
  LINE_H    = 16
  MAX_LINES = 2       # a bubble; more text: the next bubble says the rest

  # a line of text as the bubbles it takes: ["two\nlines", "the rest"]
  def self.pieces(text)
    @measure ||= Bitmap.new(8, 8).tap { |b| pbSetSmallFont(b) }
    lines = []
    cur = ""
    text.to_s.split(" ").each do |word|
      try = cur.empty? ? word : "#{cur} #{word}"
      if cur.empty? || @measure.text_size(try).width <= LINE_W
        cur = try
      else
        lines << cur
        cur = word
      end
    end
    lines << cur unless cur.empty?
    lines = [""] if lines.empty?
    lines.each_slice(MAX_LINES).map { |l| l.join("\n") }
  end

  # how long a piece stays up: about the time it takes to read
  def self.life_for(text); [1.8 + text.length * 0.05, 4.1].min; end   # +0.5s over the old 1.3/3.6 (2026-12-03: +1s was too long)

  def initialize(char, text, life)
    @char = char
    @life = life
    @viewport = Viewport.new(0, 0, Graphics.width, Graphics.height)
    @viewport.z = 99_997
    @sprite = Sprite.new(@viewport)
    lines = text.to_s.split("\n")
    bw = LINE_W + 24
    bh = lines.length * LINE_H + 8
    b = Bitmap.new(bw, bh + 2)
    pbSetSmallFont(b)
    w = [[lines.map { |l| b.text_size(l).width }.max + 12, 24].max, bw].min
    x0 = bw / 2 - w / 2
    b.fill_rect(x0, 2, w, bh - 2, Color.new(255, 255, 255, 230))
    b.fill_rect(x0, 2, w, 1, Color.new(64, 64, 64))
    b.fill_rect(x0, bh - 1, w, 1, Color.new(64, 64, 64))
    b.fill_rect(x0, 2, 1, bh - 2, Color.new(64, 64, 64))
    b.fill_rect(x0 + w - 1, 2, 1, bh - 2, Color.new(64, 64, 64))
    lines.each_with_index do |l, i|
      pbDrawShadowText(b, 0, 3 + i * LINE_H, bw, LINE_H + 2, l, Color.new(48, 48, 48), Color.new(208, 208, 200), 1)
    end
    @sprite.bitmap = b
    @sprite.ox = bw / 2
    @sprite.oy = bh
    @half = w / 2
    @start = System.uptime
    update
  end

  def update
    return if disposed?
    t = System.uptime - @start
    return dispose if t > @life || !$scene.is_a?(Scene_Map)
    # over their head, but never off the screen's sides or top
    @sprite.x = @char.screen_x.clamp(@half + 2, Graphics.width - @half - 2)
    @sprite.y = [@char.screen_y - 40, @sprite.bitmap.height + 2].max
    @sprite.opacity = t < @life - 0.3 ? 255 : (255 * (@life - t) / 0.3).to_i
  end

  def dispose
    return if disposed?
    @sprite.bitmap.dispose
    @sprite.dispose
    @viewport.dispose
    @sprite = nil
  end

  def disposed?; @sprite.nil?; end
end

#===============================================================================
# He's solid
#===============================================================================
module MinigameJackBlocks
  def passable?(x, y, dir, strict = false)
    nx = x + (dir == 6 ? 1 : dir == 4 ? -1 : 0)
    ny = y + (dir == 2 ? 1 : dir == 8 ? -1 : 0)
    return false if MinigameJack.here_at?(nx, ny) && !($DEBUG && Input.press?(Input::CTRL))
    super
  end
end
Game_Player.prepend(MinigameJackBlocks)

#===============================================================================
# His walk, tile after tile with no stop between: the next spot comes from the
# server a hair after this step ends, and a character back on its standing
# frame for even one frame looks like it stopped. So he keeps his walking
# frame WALK_GAP seconds, and only stands when nothing came by then
#===============================================================================
module MinigameJackWalk
  WALK_GAP = 0.2

  def update_pattern
    return super unless @jack_walk
    if @moved_this_frame
      @jack_stopped_at = nil
    elsif @moved_last_frame && !@step_anime && !@lock_pattern
      @jack_stopped_at = System.uptime           # just stopped: wait and see
      return
    elsif @jack_stopped_at
      return if System.uptime - @jack_stopped_at < WALK_GAP
      @jack_stopped_at = nil
      @pattern = @original_pattern               # he really stopped
      @anime_count = 0
      return
    end
    super
  end
end
PeerPlayerCharacter.prepend(MinigameJackWalk)

#===============================================================================
# Server messages and hooks
#===============================================================================
NetworkClient.on("jack_info") { |d| MinigameJack.info = d }
NetworkClient.on("jack_fx") { |d| MinigameJack.fx(d) }

# (talking to him does nothing, like any other player: challenges go through
# his chat name chip, jack_chip_* below)

EventHandlers.add(:on_frame_update, :minigame_jack, proc { MinigameJack.install_hooks; MinigameJack.update })

#===============================================================================
# JackWatch (admins, in chat): the camera follows him from map to map, the
# player is hidden and can't move; Back (or JackWatch again) stops it and puts
# the player back where they were. His game-less self is only drawn on this
# map, so the server says where he is each time that changes (jack_watch)
#===============================================================================
module MinigameJackWatch
  @watch = nil   # { map_id, x, y, dir, follower, menu_disabled } where the player was
  @at    = nil   # where he is: { map_id, x, y, hidden }

  class << self
    def watching?; !@watch.nil?; end

    def message(d)
      return stop(false) if d["stop"] || d["offline"]
      @at = { map_id: d["map_id"].to_i, x: d["x"].to_i, y: d["y"].to_i, hidden: d["hidden"] == true }
      start if d["start"]
    end

    def start
      return if watching? || !$scene.is_a?(Scene_Map)
      follower = defined?(FollowingPkmn) && $PokemonGlobal.follower_toggled
      @watch = { map_id: $game_map.map_id, x: $game_player.x, y: $game_player.y,
                 dir: $game_player.direction, follower: follower, menu_disabled: $game_system.menu_disabled }
      FollowingPkmn.toggle_off(false) if follower
      $game_player.transparent = true
      $game_system.menu_disabled = true
    end

    # tell: the server stops sending (Back pressed here)
    def stop(tell = true)
      w = @watch or return
      @watch = nil
      NetworkClient.send_msg({ action: "jack_unwatch" }) if tell
      $game_player.transparent = false
      $game_system.menu_disabled = w[:menu_disabled]
      transfer(w[:map_id], w[:x], w[:y], w[:dir])
      FollowingPkmn.toggle_on(false) if w[:follower]
    end

    def transfer(map_id, x, y, dir = 2)
      $game_temp.player_new_map_id    = map_id
      $game_temp.player_new_x         = x
      $game_temp.player_new_y         = y
      $game_temp.player_new_direction = dir
      $game_temp.player_transferring  = true
    end

    def tick
      return unless watching?
      return stop if Input.trigger?(Input::BACK)
      return if $game_temp.player_transferring || !$scene.is_a?(Scene_Map) || !@at || @at[:hidden]
      # he's on another map: go there too (onto his tile: hidden, nobody bumps)
      transfer(@at[:map_id], @at[:x], @at[:y]) if $game_map.map_id != @at[:map_id]
      camera
    end

    def camera
      return unless watching?
      c = MinigameJack.char
      return unless c && c.map == $game_map
      $game_map.display_x = c.real_x - Game_Player::SCREEN_CENTER_X
      $game_map.display_y = c.real_y - Game_Player::SCREEN_CENTER_Y
    end
  end
end

# while watching him the player doesn't walk or talk to anything
module MinigameJackWatchPlayer
  def update_command_new
    return if MinigameJackWatch.watching?
    super
  end

  def update_event_triggering
    if MinigameJackWatch.watching?
      $game_temp.interact_calling = false
      return
    end
    super
  end
end
Game_Player.prepend(MinigameJackWatchPlayer)

NetworkClient.on("jack_watch") { |d| MinigameJackWatch.message(d) }
EventHandlers.add(:on_frame_update, :minigame_jack_watch, proc { MinigameJackWatch.tick })
