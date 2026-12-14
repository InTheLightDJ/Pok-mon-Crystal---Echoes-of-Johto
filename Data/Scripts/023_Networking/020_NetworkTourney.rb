#===============================================================================
# NetworkTourney — PvP bracket tournament client.
#
# NPC event script box (one call handles everything):
#   BracketTourney("Viridian City", "MEGASTONES")
#   BracketTourney("Pewter City", "POKEMONEGGS")
#   BracketTourney("Celadon City", "SUPERITEMS")
# The city shown is always the NPC's own map (its name), whatever the event
# passes, so a copied event can't name the wrong city.
#
# Prize types:
#   MEGASTONES  — a random Mega Stone (specific stone revealed at NPC)
#   SUPERITEMS  — Master Ball, Big Nugget, Legendary Pack, Exp Share, or Lucky Egg
#   POKEMONEGGS — a random Gen 1-4 Pokémon Egg (species revealed at NPC)
#
# Flow:
#   Talk to a host → tourney_interact → tourney_status (a signup board, the
#     live bracket, or when the next one is)
#   Sign up → tourney_signup (team snapshot)
#   Your match comes up → tourney_match: the game answers tourney_ready right
#     away (so being in a menu or a wild battle doesn't lose the match), and
#     shows the bracket with your match once you're back on the map
#   tourney_battle_start → the battle (against a player in lockstep, or the AI
#     with Minigame Jack's / Ghost Guy's team: opp_ai) → tourney_result
#   Bracket changes come as tourney_bracket { board, note }: the note shows as
#     a banner at the top of the screen (no text box in the way)
#   Win it all: the prize waits at any prize-claim NPC (auction prize table)
#
# The bracket picture: TourneyBracketScreen (board = the server's boardData).
#===============================================================================

#===============================================================================
# A banner across the top of the map: news that shouldn't stop the game
#===============================================================================
module TourneyBanner
  SHOW_FRAMES = 200
  SLIDE       = 10
  HEIGHT      = 26

  @queue  = []
  @sprite = nil
  @frame  = 0

  class << self
    def push(text)
      return if text.nil? || text.to_s.empty?
      @queue << text.to_s
      @queue.shift while @queue.length > 6
    end

    def hide
      if @sprite
        @sprite.bitmap&.dispose
        @sprite.viewport&.dispose
        @sprite.dispose
      end
      @sprite = nil
    end

    # called every map frame
    def update
      if @sprite.nil?
        return if @queue.empty?
        _make(@queue.shift)
        @frame = 0
      end
      @frame += 1
      if @frame <= SLIDE
        @sprite.y = -HEIGHT + (HEIGHT * @frame / SLIDE)
      elsif @frame >= SHOW_FRAMES - SLIDE
        @sprite.y = -HEIGHT * (@frame - (SHOW_FRAMES - SLIDE)) / SLIDE
      else
        @sprite.y = 0
      end
      hide if @frame >= SHOW_FRAMES
    end

    def _make(text)
      vp = Viewport.new(0, 0, Graphics.width, HEIGHT)
      vp.z = 99_998
      bmp = Bitmap.new(Graphics.width, HEIGHT)
      bmp.fill_rect(0, 0, bmp.width, HEIGHT, Color.new(24, 32, 72, 235))
      bmp.fill_rect(0, HEIGHT - 2, bmp.width, 2, Color.new(248, 208, 48))
      pbSetSystemFont(bmp)
      bmp.font.size = 18
      t = TourneyBracketScreen.fit(bmp, text, bmp.width - 8)
      pbDrawTextPositions(bmp, [[t, bmp.width / 2, 5, :center, Color.new(248, 248, 248), Color.new(0, 0, 0, 0)]])
      @sprite = Sprite.new(vp)
      @sprite.bitmap = bmp
      @sprite.y = -HEIGHT
    end
  end
end

# battles and other scenes take the map's spritesets away: the banner goes too
class Scene_Map
  alias _tourney_banner_dispose disposeSpritesets unless method_defined?(:_tourney_banner_dispose)
  def disposeSpritesets
    TourneyBanner.hide
    _tourney_banner_dispose
  end
end

#===============================================================================
# The bracket picture
#===============================================================================
class TourneyBracketScreen
  BG        = Color.new(20, 24, 48)
  PANEL     = Color.new(36, 44, 88)
  LINE      = Color.new(120, 132, 176)
  GOLD      = Color.new(248, 208, 48)
  GOLD_DARK = Color.new(176, 128, 16)
  WHITE     = Color.new(248, 248, 248)
  INK       = Color.new(32, 32, 40)
  DIM       = Color.new(112, 116, 140)
  LOSER_BG  = Color.new(64, 68, 92)
  ME        = Color.new(80, 200, 248)
  FIGHT     = Color.new(232, 64, 56)
  CLEAR     = Color.new(0, 0, 0, 0)
  SLOT_H    = 18
  SLOT_TEXT_DY = 3   # the name's drop inside its box (centres the narrow font)
  TOP       = 52
  BOTTOM    = 268

  # text cut to fit a width (with "..")
  def self.fit(bmp, text, width)
    text = text.to_s
    return text if bmp.text_size(text).width <= width
    while text.length > 1 && bmp.text_size(text + "..").width > width
      text = text[0...-1]
    end
    text + ".."
  end

  # mode :bracket (board) or :signup (status). opts: :footer, :auto_close
  # (frames), :focus (a match id to blink), :close_on_start
  def initialize(mode, data, opts = {})
    @mode = mode
    @data = data || {}
    @opts = opts
    @blink = 0
  end

  def self.show(mode, data, opts = {})
    new(mode, data, opts).main
  end

  def main
    @vp = Viewport.new(0, 0, Graphics.width, Graphics.height)
    @vp.z = 99_999
    @bg = Sprite.new(@vp)
    @bg.bitmap = Bitmap.new(Graphics.width, Graphics.height)
    @fx = Sprite.new(@vp)
    @fx.bitmap = Bitmap.new(Graphics.width, Graphics.height)
    @seen = NetworkTourney.board_version
    draw
    frames = 0
    pbSEPlay("GUI menu open") rescue nil
    loop do
      Graphics.update
      Input.update
      NetworkClient.update
      frames += 1
      blink_update
      # the bracket changed while it's open: draw the new one
      if @mode == :bracket && NetworkTourney.board_version != @seen
        @seen = NetworkTourney.board_version
        @data = NetworkTourney.board || @data
        draw
      end
      break if @opts[:close_on_start] && NetworkTourney.battle_waiting?
      break if @opts[:auto_close] && frames >= @opts[:auto_close]
      if frames > 8 && (Input.trigger?(Input::USE) || Input.trigger?(Input::BACK))
        pbPlayCloseMenuSE rescue nil
        break
      end
    end
  ensure
    @bg&.bitmap&.dispose
    @bg&.dispose
    @fx&.bitmap&.dispose
    @fx&.dispose
    @vp&.dispose
  end

  #-----------------------------------------------------------------------------
  def draw
    b = @bg.bitmap
    b.clear
    b.fill_rect(0, 0, b.width, b.height, BG)
    @mode == :signup ? draw_signup(b) : draw_bracket(b)
  end

  def header(b, title, sub)
    b.fill_rect(0, 0, b.width, 36, PANEL)
    b.fill_rect(0, 36, b.width, 2, GOLD)
    pbSetSystemFont(b)
    b.font.size = 22
    pbDrawTextPositions(b, [[TourneyBracketScreen.fit(b, title, b.width - 8), b.width / 2, 1, :center, GOLD, CLEAR]])
    b.font.size = 16
    pbDrawTextPositions(b, [[TourneyBracketScreen.fit(b, sub, b.width - 8), b.width / 2, 19, :center, WHITE, CLEAR]])
  end

  def footer(b, text)
    b.fill_rect(0, BOTTOM + 2, b.width, b.height - BOTTOM - 2, PANEL)
    pbSetSystemFont(b)
    b.font.size = 16
    pbDrawTextPositions(b, [[TourneyBracketScreen.fit(b, text, b.width - 8), b.width / 2, BOTTOM + 4, :center, WHITE, CLEAR]])
  end

  # a name in a box: :empty / :bye / :plain / :winner / :loser / :champ
  def slot(b, x, y, w, name, kind, me = false)
    border = me ? ME : (kind == :winner || kind == :champ ? GOLD_DARK : LINE)
    fill = case kind
           when :winner, :champ then GOLD
           when :loser          then LOSER_BG
           when :empty, :bye    then PANEL
           else                      WHITE
           end
    b.fill_rect(x, y, w, SLOT_H, border)
    b.fill_rect(x + 1, y + 1, w - 2, SLOT_H - 2, fill)
    pbSetNarrowFont(b)
    b.font.size = 18
    color = case kind
            when :loser, :empty, :bye then DIM
            else INK
            end
    color = Color.new(24, 96, 176) if me && kind == :plain
    text = kind == :empty ? "- - -" : kind == :bye ? "BYE" : name.to_s
    pbDrawTextPositions(b, [[TourneyBracketScreen.fit(b, text, w - 6), x + 4, y + SLOT_TEXT_DY, :left, color, CLEAR]])
    b.fill_rect(x + 3, y + SLOT_H / 2, b.text_size(TourneyBracketScreen.fit(b, text, w - 6)).width + 2, 1, DIM) if kind == :loser
  end

  def draw_bracket(b)
    d = @data
    size = (d["size"] || 8).to_i
    size = 2 if size < 2
    rounds = (d["rounds"] || []).dup
    me = d["me"].to_s.downcase
    header(b, _INTL("{1} Tournament", d["city"] || "Kanto"), _INTL("Prize: {1}", d["prize"] || "???"))
    nrounds = rounds.length
    nrounds = Math.log2(size).round if nrounds == 0
    cols = nrounds + 1
    gap = 6
    colw = (b.width - 8 - (cols - 1) * gap) / cols
    xs = (0...cols).map { |c| 4 + c * (colw + gap) }
    short = colw < 96
    labels = (0...nrounds).map do |r|
      name = rounds[r] || ""
      short ? (name.start_with?("Quarter") ? "Quarters" : name.start_with?("Semi") ? "Semis" : name) : name
    end
    labels << (short ? "Champ" : "Champion")
    pbSetSystemFont(b)
    b.font.size = 16
    labels.each_with_index do |l, c|
      pbDrawTextPositions(b, [[TourneyBracketScreen.fit(b, l, colw), xs[c] + colw / 2, 38, :center, GOLD, CLEAR]])
    end
    matches = d["matches"] || []
    by = {}
    matches.each { |m| by[[m["round"].to_i, m["index"].to_i]] = m }
    h = BOTTOM - TOP
    @slots = {}   # match id => [[x, y], [x, y]]
    nrounds.times do |r|
      count = size / (2**(r + 1))
      band = h.to_f / count
      count.times do |i|
        m = by[[r, i]] || {}
        cy = (TOP + band * (i + 0.5)).round
        y1 = cy - SLOT_H - 1
        y2 = cy + 1
        x = xs[r]
        # the lines to the next round
        nx = xs[r + 1]
        jx = x + colw
        b.fill_rect(jx, y1 + SLOT_H / 2, 2, 1, LINE)
        b.fill_rect(jx, y2 + SLOT_H / 2, 2, 1, LINE)
        b.fill_rect(jx + 1, y1 + SLOT_H / 2, 1, y2 - y1 + 1, LINE)
        if r + 1 < nrounds
          ncount = count / 2
          nband = h.to_f / ncount
          ncy = (TOP + nband * (i / 2 + 0.5)).round
          ty = (i.even? ? ncy - SLOT_H - 1 : ncy + 1) + SLOT_H / 2
        else
          ty = (TOP + h / 2.0).round
        end
        kx = nx - 3
        win = m["winner"]
        lc = win ? GOLD : LINE
        b.fill_rect(jx + 1, cy, kx - jx, 1, lc)
        b.fill_rect(kx, [cy, ty].min, 1, (cy - ty).abs + 1, lc)
        b.fill_rect(kx, ty, nx - kx, 1, lc)
        # the two names
        [[m["p1"], y1], [m["p2"], y2]].each_with_index do |(side, y), si|
          name = side ? side["name"] : nil
          kind = if m["status"] == "bye" && name.nil? then :bye
                 elsif name.nil? then :empty
                 elsif win && win == name then :winner
                 elsif win then :loser
                 else :plain
                 end
          slot(b, x, y, colw, name, kind, !name.nil? && name.downcase == me)
        end
        @slots[m["id"]] = [[x, y1], [x, y2], colw] if m["status"] == "active" && m["id"]
      end
    end
    # the champion
    champ = d["champion"]
    cy = (TOP + h / 2.0).round - SLOT_H / 2
    slot(b, xs[nrounds], cy, colw, champ, champ ? :champ : :empty, champ && champ.downcase == me)
    if champ
      pbSetSystemFont(b)
      b.font.size = 16
      pbDrawTextPositions(b, [[_INTL("WINNER"), xs[nrounds] + colw / 2, cy - 20, :center, GOLD, CLEAR]])
    end
    footer(b, @opts[:footer] || bracket_footer(d))
  end

  # what the player most wants to know
  def bracket_footer(d)
    me = d["me"].to_s.downcase
    return _INTL("{1} is the champion!", d["champion"]) if d["champion"]
    return _INTL("Press a key to close") if me.empty?
    mine = (d["matches"] || []).select do |m|
      [m["p1"], m["p2"]].any? { |s| s && s["name"].to_s.downcase == me }
    end
    return _INTL("Press a key to close") if mine.empty?
    last = mine.max_by { |m| m["round"].to_i }
    if last["winner"] && last["winner"].to_s.downcase != me
      return _INTL("You're out - good games! Watch the rest here.")
    end
    other = [last["p1"], last["p2"]].compact.find { |s| s["name"].to_s.downcase != me }
    case last["status"]
    when "active" then _INTL("{1}: you vs {2} - FIGHT!", last["label"], other ? other["name"] : "???")
    when "ready"  then _INTL("Next: {1} vs {2}", last["label"], other ? other["name"] : "???")
    when "done", "bye" then _INTL("You're through! Waiting for your next opponent...")
    else _INTL("Waiting for your next opponent...")
    end
  end

  def draw_signup(b)
    d = @data
    header(b, _INTL("{1} Tournament", d["city"] || "Kanto"), _INTL("Prize: {1}", d["prize_label"] || d["prize_id"] || "???"))
    players = d["players"] || []
    secs = (d["time_left_s"] || 0).to_i
    pbSetSystemFont(b)
    b.font.size = 18
    pbDrawTextPositions(b, [[_INTL("Signed up: {1}/8", players.length), 8, 42, :left, WHITE, CLEAR],
                            [_INTL("Closes in {1}:{2}", secs / 60, format("%02d", secs % 60)), b.width - 8, 42, :right, GOLD, CLEAR]])
    w = (b.width - 8 * 3) / 2
    8.times do |i|
      col = i / 4
      row = i % 4
      x = 8 + col * (w + 8)
      y = 72 + row * 44
      name = players[i]
      slot(b, x, y, w, name, name ? :plain : :empty, name && name.to_s.downcase == NetworkAuth.username.to_s.downcase)
      pbSetSystemFont(b)
      b.font.size = 14
      pbDrawTextPositions(b, [[(i + 1).to_s, x - 2, y + 19, :left, DIM, CLEAR]])
    end
    need = [4 - players.length, 0].max
    note = need > 0 ? _INTL("Needs {1} more to start (4-8 players)", need) : _INTL("Starts when signups close (or at 8)")
    footer(b, @opts[:footer] || note)
  end

  # the fighting matches' boxes blink red
  def blink_update
    return unless @slots
    @blink += 1
    return unless @blink % 20 == 0
    f = @fx.bitmap
    f.clear
    return if (@blink / 20).odd?
    @slots.each_value do |(a, c, w)|
      [a, c].each do |(x, y)|
        f.fill_rect(x, y, w, 2, FIGHT)
        f.fill_rect(x, y + SLOT_H - 2, w, 2, FIGHT)
        f.fill_rect(x, y, 2, SLOT_H, FIGHT)
        f.fill_rect(x + w - 2, y, 2, SLOT_H, FIGHT)
      end
    end
  end
end

#===============================================================================
# The client
#===============================================================================
module NetworkTourney
  # ── State ────────────────────────────────────────────────────────────────────
  @@status_ready   = false
  @@cached_status  = nil
  @@signup_ready   = false
  @@signup_result  = nil
  @@pending_match  = nil   # tourney_match: shown when back on the map
  @@pending_start  = nil   # tourney_battle_start: run when back on the map
  @@in_match       = false
  @@board          = nil   # the latest bracket (boardData)
  @@board_version  = 0
  @@notices        = []    # [:message, text] / [:board, title]: shown when back on the map
  @@ready_sent     = {}    # battle_id => true
  @@current_bid    = nil   # the battle_id of the last tourney_match

  def self.board;          @@board;          end
  def self.board_version;  @@board_version;  end
  def self.battle_waiting?; !@@pending_start.nil?; end

  def self._set_board(b)
    return unless b.is_a?(Hash)
    @@board = b
    @@board_version += 1
  end

  # ── Called by event handlers ─────────────────────────────────────────────────
  def self._set_status(data)
    @@cached_status = data
    @@status_ready  = true
    _set_board(data["board"]) if data && data["board"]
  end

  def self._set_signup_result(data)
    @@signup_result = data
    @@signup_ready  = true
  end

  def self.notice(text)
    @@notices << [:message, text]
  end

  def self.notice_board(footer = nil)
    @@notices << [:board, footer]
  end

  # tourney_match: ready up at once (the team as it is now), show it later
  def self._on_match(data)
    _set_board(data["board"])
    bid = data["battle_id"]
    unless @@ready_sent[bid]
      @@ready_sent[bid] = true
      _send({ action: 'tourney_ready', battle_id: bid,
              team: _serialize_team($player.party), trainer_sprite: $player.trainer_type.to_s })
    end
    @@current_bid = bid
    # a start still waiting from an older match (the player was in a menu) is dead now
    @@pending_start = nil if @@pending_start && @@pending_start["battle_id"] != bid
    @@pending_match = data unless @@in_match
    TourneyBanner.push(_INTL("{1}: you vs {2}!", data["match_label"] || "Your match", data["opponent"] || "???"))
  end

  def self._set_pending_start(data)
    # only the start of the match the server gave us last
    return if @@current_bid && data["battle_id"] != @@current_bid
    @@pending_start = data
  end

  # the server said this match is over: its start must not run any more
  def self._match_ended(bid)
    @@pending_start = nil if @@pending_start && (bid.nil? || @@pending_start["battle_id"] == bid)
  end

  # ── Network helpers ───────────────────────────────────────────────────────────
  def self._send(hash)
    NetworkClient.send_msg(hash)
  end

  def self._wait(frames = 150, &block)
    frames.times do
      Graphics.update; Input.update; NetworkClient.update
      return true if block.call
    end
    false
  end

  def self._serialize_team(party)
    party.filter_map { |p| p && !p.egg? ? NetworkTrade.serialize_pokemon(p) : nil }
  end

  # ── Prize delivery (reuse auction delivery) ───────────────────────────────────
  def self._deliver_prizes(prizes)
    return if prizes.nil? || prizes.empty?
    NetworkAuction._deliver_prizes(prizes)
  end

  # ── on_frame_update: news and battles, once the player is free ────────────────
  def self._free?
    $scene.is_a?(Scene_Map) && !$game_system.map_interpreter.running? &&
      !$game_temp.message_window_showing && !$game_temp.in_menu && !$game_player.move_route_forcing
  end

  def self.process_pending
    return unless $scene.is_a?(Scene_Map)
    TourneyBanner.update
    return if @@in_match
    return unless _free?

    if @@pending_start
      data = @@pending_start
      @@pending_start = nil
      @@pending_match = nil
      @@in_match = true
      TourneyBanner.hide
      begin
        _run_tourney_battle(data)
      ensure
        @@in_match = false
      end
      return
    end

    if @@pending_match && NetworkClient.connected?
      data = @@pending_match
      @@pending_match = nil
      TourneyBanner.hide
      if @@board
        TourneyBracketScreen.show(:bracket, @@board,
          footer: _INTL("{1}: you vs {2}! Get ready...", data["match_label"] || "Match", data["opponent"] || "???"),
          close_on_start: true, auto_close: 40 * 10)
      else
        pbMessage(_INTL("Tournament match ready!\n{1}: {2} vs {3}\nGet ready!",
                        data['match_label'] || 'Match', NetworkAuth.username, data['opponent'] || '???'))
      end
      TourneyBanner.push(_INTL("Waiting for {1}...", data["opponent"] || "your opponent")) unless @@pending_start
      return
    end

    unless @@notices.empty?
      kind, arg = @@notices.shift
      if kind == :board
        TourneyBracketScreen.show(:bracket, @@board, footer: arg) if @@board
      else
        pbMessage(arg)
      end
    end
  end

  # ── Battles ───────────────────────────────────────────────────────────────────
  def self._run_tourney_battle(data)
    return _run_ai_battle(data) if data["opp_ai"]
    battle_id  = data['battle_id']
    seed       = data['seed'].to_i
    opp_name   = data['opp_name']   || 'Opponent'
    opp_sprite = data['opp_sprite'] || 'POKEMONTRAINER_1'
    is_p1      = data['is_player1']

    srand(seed)

    opp_sym     = opp_sprite.to_sym
    opp_sym     = :POKEMONTRAINER_1 unless GameData::TrainerType.exists?(opp_sym)
    opp_trainer = NPCTrainer.new(opp_name, opp_sym)
    opp_trainer.party = (data['opp_team'] || []).filter_map { |d| NetworkTrade.deserialize_pokemon(d) }

    if opp_trainer.party.empty?
      pbMessage(_INTL("Could not load {1}'s team. The match goes by what's left of each team.", opp_name))
      _send({ action: 'tourney_result', battle_id: battle_id, winner: nil,
              pokemon_remaining: $player.party.count { |p| p && !p.egg? && !p.fainted? },
              total_hp: $player.party.sum { |p| (p && !p.egg? && !p.fainted?) ? p.hp : 0 } })
      return
    end

    player_trainers, ally_items, player_party, party_starts =
      BattleCreationHelperMethods.set_up_player_trainers(opp_trainer.party)
    player_party = player_party.map { |p| p ? Marshal.load(Marshal.dump(p)) : nil }

    scene  = BattleCreationHelperMethods.create_battle_scene
    battle = Battle::TourneyPvP.new(
      scene, player_party, opp_trainer.party,
      player_trainers, [opp_trainer],
      battle_id
    )
    battle.is_challenger  = is_p1
    battle.net_rng        = Random.new(seed)   # its own dice from the first turn (033_NetworkBattleSync.rb)
    battle.party1starts   = party_starts
    battle.party2starts   = [0]
    battle.ally_items     = ally_items
    battle.items          = []
    battle.internalBattle = true
    battle.expGain        = false
    battle.moneyGain      = false

    setBattleRule("single") if $game_temp.battle_rules["size"].nil?
    # Same fix as Battle::NetworkPvP#_run_battle (004_NetworkBattle.rb) — force
    # neutral weather/terrain/environment so two players standing on different
    # maps can't silently simulate the same moves under different conditions.
    setBattleRule("weather", :None)      if $game_temp.battle_rules["defaultWeather"].nil?
    setBattleRule("terrain", :None)      if $game_temp.battle_rules["defaultTerrain"].nil?
    setBattleRule("environment", :None)  if $game_temp.battle_rules["environment"].nil?
    BattleCreationHelperMethods.prepare_battle(battle)
    battle.switchStyle = false
    $game_temp.clear_battle_rules

    # the battle log, for \issue (the tournament never wrote one)
    NetworkBattleLog.start(NetworkAuth.username, opp_name, player_party, opp_trainer.party) rescue nil
    NetworkBattleLog.note("Tournament match #{battle_id} (seed #{seed}, #{is_p1 ? 'player 1' : 'player 2'})") rescue nil
    begin
      bgm = pbGetTrainerBattleBGM([opp_trainer])
      pbBattleAnimation(bgm, 1, [opp_trainer]) do
        pbSceneStandby { battle.pbStartBattle }
      end
    ensure
      battle.net_cleanup
      NetworkBattleLog.close(battle.instance_variable_get(:@tourney_timed_out) ? "timed out" : "decision #{battle.decision}") rescue nil
    end

    my_remaining = 0
    my_total_hp  = 0
    begin
      battle.pbParty(0).each do |pkmn|
        next unless pkmn
        next if pkmn.fainted? || pkmn.egg?
        my_remaining += 1
        my_total_hp  += pkmn.hp
      end
    rescue => e
      puts "[Tourney] Stat collection error: #{e.message}"
    end

    timed_out = battle.instance_variable_get(:@tourney_timed_out)
    winner_username = if timed_out
      nil
    elsif battle.decision == Battle::Outcome::WIN
      NetworkAuth.username
    else
      opp_name
    end

    _send({
      action:            'tourney_result',
      battle_id:         battle_id,
      winner:            winner_username,
      pokemon_remaining: my_remaining,
      total_hp:          my_total_hp,
    })
  end

  # Ghost Guy: his tuned Ghost team (GhostTrainer.tuned) at the level he's given
  def self._ghost_pokemon(species, level, trainer)
    pkmn = Pokemon.new(species, level, trainer)
    if defined?(GhostTrainer) && GhostTrainer.respond_to?(:tuned)
      GhostTrainer.tuned(pkmn) rescue nil
    end
    pkmn
  end

  # against Minigame Jack / Ghost Guy: the AI plays their team, here, with the
  # tournament's rules (a copy of your party, neutral weather / terrain); this
  # game reports for both sides (their side has no game)
  def self._run_ai_battle(data)
    battle_id = data["battle_id"]
    srand(data["seed"].to_i)
    kind = data["opp_kind"].to_s
    tt = data["opp_sprite"].to_s.to_sym
    if kind == "ghost" && defined?(GHOST_TRAINER_TYPE) && GameData::TrainerType.exists?(GHOST_TRAINER_TYPE)
      tt = GHOST_TRAINER_TYPE
    end
    tt = :POKEMONTRAINER_Ethan unless GameData::TrainerType.exists?(tt)
    tt = :POKEMONTRAINER_1 unless GameData::TrainerType.exists?(tt)
    trainer = NPCTrainer.new(data["opp_name"] || "Opponent", tt)
    trainer.party = Array(data["opp_team"]).filter_map do |d|
      s = d["species"].to_s.to_sym
      next unless GameData::Species.exists?(s)
      lv = d["level"].to_i.clamp(1, Settings::MAXIMUM_LEVEL)
      kind == "ghost" ? _ghost_pokemon(s, lv, trainer) : Pokemon.new(s, lv, trainer)
    end.first(6)
    trainer.lose_text = kind == "ghost" ? "...boo." : "gg"
    if trainer.party.empty?
      _send({ action: "tourney_result", battle_id: battle_id, winner: NetworkAuth.username,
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
    left = b.pbParty(0).compact.reject { |p| p.fainted? || p.egg? }
    _send({ action: "tourney_result", battle_id: battle_id,
            winner: b.decision == Battle::Outcome::WIN ? NetworkAuth.username : trainer.name,
            pokemon_remaining: left.length, total_hp: left.sum(&:hp) })
  end

  # ── NPC dialog — called from BracketTourney(city, prize_type) ─────────────────
  def self.show_dialog(city, prize_type)
    unless NetworkAuth.logged_in?
      pbMessage(_INTL("You need to be online to use the Tournament Host."))
      return
    end
    # the host's own city (its map), not whatever the event says
    here = (pbGetMapNameFromId($game_map.map_id) rescue nil).to_s
    city = here unless here.empty?

    @@status_ready = false
    _send({ action: 'tourney_interact', city: city, prize_type: prize_type })
    _wait(150) { @@status_ready }

    status = @@cached_status
    unless status && @@status_ready
      pbMessage(_INTL("The Tournament Host is offline. Try again in a moment."))
      return
    end

    case status['phase'] || 'idle'
    when 'idle'
      next_in = (status['next_in_s'] || 0).to_i
      if status['last_board'].is_a?(Hash)
        TourneyBracketScreen.show(:bracket, status['last_board'], footer: _INTL("Last tournament's results"))
      end
      if next_in > 0
        days  = next_in / 86_400
        hours = (next_in % 86_400) / 3600
        mins  = (next_in % 3600) / 60
        left = days > 0 ? _INTL("{1} day(s), {2} hr", days, hours) : hours > 0 ? _INTL("{1} hr {2} min", hours, mins) : _INTL("{1} min", [mins, 1].max)
        pbMessage(_INTL("No tournament right now.\nThe next one can start Monday at noon (in {1}).", left))
      else
        pbMessage(_INTL("A tournament signup just opened! Talk to me again in a moment."))
      end

    when 'signup'
      TourneyBracketScreen.show(:signup, status)
      if status['in_signup']
        pbMessage(_INTL("You're registered! Stay online - your first match starts when signups close."))
        return
      end
      return unless pbConfirmMessage(_INTL("Register for the {1} tournament?", status['city'] || city))
      if $player.party.none? { |p| p && !p.egg? }
        pbMessage(_INTL("You need at least one Pokémon to enter."))
        return
      end
      @@signup_ready = false
      _send({ action: 'tourney_signup', trainer_sprite: $player.trainer_type.to_s,
              team: _serialize_team($player.party) })
      _wait(150) { @@signup_ready }
      result = @@signup_result
      if result && @@signup_ready && result['success']
        pbMessage(_INTL("You're in! You're trainer #{1}.\nStay online - the bracket is drawn when signups close (4-8 players).", result['position']))
      else
        msg = result && @@signup_ready ? result['message'] : _INTL("Registration failed. Try again in a moment.")
        pbMessage(msg.to_s)
      end

    when 'active'
      if status['board'].is_a?(Hash)
        TourneyBracketScreen.show(:bracket, status['board'])
      else
        pbMessage(_INTL("The tournament is in progress!\n\n{1}", status['bracket'] || ''))
      end
    end
  end

  def self._prize_display(prize_type, prize_id, prize_idtype)
    return '???' unless prize_type && prize_id
    case prize_type
    when 'MEGASTONES'  then "Mega Stone (#{prize_id})"
    when 'SUPERITEMS'  then prize_id.capitalize
    when 'POKEMONEGGS' then "#{prize_id} Egg"
    else prize_id
    end
  end
end

#===============================================================================
# Battle::TourneyPvP — subclass of Battle::NetworkPvP that uses tourney_*
# events and sends tourney_result after each match. Its listeners are its own:
# cleaned up one by one (NetworkClient.remove), so the game's other listeners
# for the same events (disconnected, the match-over news) stay.
#===============================================================================
class Battle::TourneyPvP < Battle::NetworkPvP
  def initialize(scene, my_party, opp_party, my_trainers, opp_trainers, battle_id)
    super
    @tourney_timed_out = false
    @tourney_ended     = false
  end

  def _register_net_callbacks
    @net_cbs = []
    reg = lambda { |ev, &blk| @net_cbs << [ev, NetworkClient.on(ev, &blk)] }
    reg.call('tourney_moves_ready') do |d|
      next unless _this_match?(d)
      @current_turn_seed    = d['turn_seed']
      # by the battler it's for (Battle::NetworkAI looks it up that way since
      # duels went doubles-ready): a tournament is singles, theirs is battler 1.
      # (A bare move here was never found: their Pokémon never moved on our screen.)
      @net_opp_move_pending = d['opp_move'] ? { 1 => d['opp_move'] } : {}
      @net_moves_ready      = true
    end
    reg.call('tourney_opp_switch_result') { |d| @opp_switch_queue << d['party_slot'].to_i if _this_match?(d) }
    reg.call('tourney_timeout')           { |d| (@tourney_timed_out = true; @battle_ended_ext = true) if _this_match?(d) }
    reg.call('tourney_match_over')        { |d| _match_over(d) }
    reg.call('tourney_disqualified')      { |d| (@tourney_ended = true; @battle_ended_ext = true) if _this_match?(d) }
    reg.call('disconnected')              { |_| @lost_connection = true; @battle_ended_ext = true }
    reg.call('tourney_hp_sync')           { |d| (@hp_sync_data = d['hp']; @hp_sync_received = true) if _this_match?(d) }
    reg.call('tourney_hp_update')         { |d| @hp_update_queue << d if _this_match?(d) }
  end

  # a message for another match (an older one, or someone else's) is ignored;
  # one without a battle_id (an older server) is taken as this match's
  def _this_match?(d)
    !d.is_a?(Hash) || d['battle_id'].nil? || d['battle_id'] == @battle_id
  end

  # the server decided it (a forfeit, a disconnect, the other game's report)
  def _match_over(d)
    return if d['battle_id'] && d['battle_id'] != @battle_id
    @tourney_ended = true
    @tourney_won   = d['result'] == 'won'
    @battle_ended_ext = true
  end

  def net_cleanup
    (@net_cbs || []).each { |ev, blk| NetworkClient.remove(ev, blk) }
    @net_cbs = []
  end

  def _net_send_my_choice
    c = @choices[0]
    data = case c[0]
           when :UseMove   then { 'action' => 'fight',  'move_index' => c[1], 'target_index' => c[3],
                                  'mega' => pbRegisteredMegaEvolution?(0) }
           when :SwitchOut then { 'action' => 'switch', 'party_slot' => c[1] }
           when :Run       then { 'action' => 'run' }
           else                 { 'action' => 'forced' }
           end
    NetworkClient.send_msg({ action: 'tourney_move', battle_id: @battle_id, move: data })
  end

  def pbSwitchInBetween(idxBattler, checkLaxOnly = false, canCancel = false)
    if pbOwnedByPlayer?(idxBattler)
      slot = pbPartyScreen(idxBattler, checkLaxOnly, canCancel)
      NetworkClient.send_msg({ action: 'tourney_faint_switch',
                               battle_id: @battle_id, party_slot: slot })
      return slot
    else
      until !@opp_switch_queue.empty? || @battle_ended_ext
        Graphics.update; Input.update; NetworkClient.update
      end
      return @battle_ended_ext ? 0 : @opp_switch_queue.shift
    end
  end

  # each round's own view: HP and status (the server settles both games'
  # reports and sends each back in its own order, handlers/tourney.js)
  def _send_hp_sync
    hp = @battlers.map { |b| b ? { 'hp' => b.hp, 'status' => b.status.to_s } : nil }
    NetworkClient.send_msg({ action: 'tourney_turn_sync', battle_id: @battle_id, hp: hp })
  end

  def _net_after_hp_reduced(battler)
    return if @battle_ended_ext
    if @is_challenger
      NetworkClient.send_msg({ action: 'tourney_hp_update', battle_id: @battle_id,
                               idx: battler.index, hp: battler.hp })
    else
      challenger_idx = battler.index ^ 1
      60.times do
        NetworkClient.update
        update = @hp_update_queue.find { |u| u['idx'].to_i == challenger_idx }
        if update
          @hp_update_queue.delete(update)
          battler.hp = update['hp'].to_i
          break
        end
        Graphics.update; Input.update
      end
    end
  end

  def pbRunMenu(idxBattler)
    return false unless pbConfirmMessage(_INTL("Forfeit this tournament match?"))
    NetworkClient.send_msg({ action: 'tourney_forfeit', battle_id: @battle_id })
    @decision = Battle::Outcome::LOSE
    true
  end

  private

  def _net_check_ext_end
    return false unless @battle_ended_ext
    return false if decided?
    if @lost_connection
      pbDisplayPaused(_INTL("Lost connection to the server."))
      @decision = Battle::Outcome::LOSE
    elsif @tourney_timed_out
      pbDisplayPaused(_INTL("Time's up! The match goes to whoever has more left."))
      @decision = Battle::Outcome::LOSE   # the server decides by what's left
    elsif @tourney_ended
      pbDisplayPaused(@tourney_won ? _INTL("Your opponent is out - you win the match!") : _INTL("Match over!"))
      @decision = @tourney_won ? Battle::Outcome::WIN : Battle::Outcome::LOSE
    end
    @command_phase = false
    true
  end
end

#===============================================================================
# TCP event handlers: no text boxes here (these run in the middle of whatever
# the game is doing, battles included). News goes to the banner; what needs a
# box waits for the map (NetworkTourney.process_pending).
#===============================================================================

NetworkClient.on('tourney_status') do |data|
  NetworkTourney._set_status(data)
end

NetworkClient.on('tourney_signup_response') do |data|
  NetworkTourney._set_signup_result(data)
end

NetworkClient.on('tourney_signup_update') do |data|
  TourneyBanner.push(_INTL("Tournament signups: {1}/8", data['player_count'] || 0))
end

NetworkClient.on('tourney_cancelled') do |_data|
  NetworkTourney.notice(_INTL("The tournament was cancelled - not enough players signed up.\nThe next one can start Monday at noon."))
end

NetworkClient.on('tourney_started') do |data|
  NetworkTourney._set_board(data['board'])
  TourneyBanner.push(_INTL("The {1} tournament has started!", data['city'] || ''))
  NetworkTourney.notice_board(_INTL("The bracket is set! Good luck!")) if data['board']
end

NetworkClient.on('tourney_match') do |data|
  NetworkTourney._on_match(data)
end

NetworkClient.on('tourney_battle_start') do |data|
  NetworkTourney._set_pending_start(data)
end

NetworkClient.on('tourney_bracket') do |data|
  NetworkTourney._set_board(data['board'])
  TourneyBanner.push(data['note']) if data['note'] && !data['quiet']
end

NetworkClient.on('tourney_match_over') do |data|
  NetworkTourney._match_ended(data['battle_id'])
  winner = data['winner'] || '???'
  if data['result'] == 'won'
    unless data['final']
      NetworkTourney.notice(_INTL("You won {1}!\nYour party is healed for the next round.", data['label'] || _INTL("the match")))
    end
  else
    NetworkTourney.notice(_INTL("You lost {1}. {2} moves on!\nTalk to a Tournament Host to watch the bracket.", data['label'] || _INTL("the match"), winner))
  end
end

NetworkClient.on('tourney_heal') do |_data|
  $player.party.each { |p| p&.heal }
end

NetworkClient.on('tourney_complete') do |data|
  NetworkTourney._set_board(data['board'])
  winner = data['winner']      || '???'
  label  = data['prize_label'] || '???'
  NetworkTourney.notice_board(_INTL("{1} is the champion!", winner))
  if data['you_won']
    NetworkTourney.notice(_INTL("You won the tournament!\nYou earned: {1}!\nClaim it from any prize-claim NPC.", label))
  else
    NetworkTourney.notice(_INTL("Tournament over!\n{1} wins and takes home {2}!\nBetter luck next time!", winner, label))
  end
end

NetworkClient.on('tourney_disqualified') do |data|
  NetworkTourney._match_ended(data['battle_id'])
  NetworkTourney.notice(_INTL("You were disqualified from the tournament.\nReason: {1}", data['reason'] || _INTL("unknown")))
end

# Frame-update hook — news and battles when the player is free
EventHandlers.add(:on_frame_update, :network_tourney_pending,
  proc { NetworkTourney.process_pending }
)

#===============================================================================
# BracketTourney(city, prize_type) — called from NPC event script boxes.
#===============================================================================
def BracketTourney(city, prize_type)
  NetworkTourney.show_dialog(city, prize_type)
end

#===============================================================================
# ClaimEventPrizes — standalone prize-claim NPC.
# Place this call in any event script box to let players collect pending prizes
# from tournaments (and auctions — they share the same prize table).
#
#   ClaimEventPrizes()
#
# Shows prize count, asks to claim, delivers items/eggs directly to party/PC.
#===============================================================================
def ClaimEventPrizes
  unless NetworkAuth.logged_in?
    pbMessage(_INTL("You need to be online to claim prizes."))
    return
  end

  # Use the auction module's request/wait flow — it has the working permanent listener.
  NetworkAuction.request_status
  status = NetworkAuction.wait_status
  unless status
    pbMessage(_INTL("Could not reach the server. Try again in a moment."))
    return
  end

  pending_count = status['pending'] || 0

  if pending_count == 0
    pbMessage(_INTL("You have no unclaimed prizes right now.\nWin a tournament or auction to earn prizes!"))
    return
  end

  return unless pbConfirmMessage(_INTL("You have {1} unclaimed prize(s)!\nClaim them now?", pending_count))

  NetworkAuction.request_claim
  data = NetworkAuction.wait_claim
  if data && data['success'] && data['prizes'] && !data['prizes'].empty?
    NetworkAuction._deliver_prizes(data['prizes'])
  else
    pbMessage(_INTL("Could not retrieve prizes. Try again or contact an admin."))
  end
end
