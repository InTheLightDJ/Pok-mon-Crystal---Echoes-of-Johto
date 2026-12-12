#===============================================================================
# NetworkBugContest
#
# Submits the player's 1st-place Bug Contest score to the server leaderboard,
# caches the top-10 board received from the server, and provides
# pbShowBugContestLeaderboard for use by an in-game event (e.g. a wall poster).
#
# Wall poster event script:  pbShowBugContestLeaderboard
#===============================================================================

# Persist the board across saves
class PokemonGlobalMetadata
  attr_accessor :bug_contest_board  # Array of { 'name' => str, 'score' => int }
end

EventHandlers.add(:on_new_game, :init_bug_contest_board, proc {
  $PokemonGlobal.bug_contest_board = nil
})

EventHandlers.add(:on_load, :migrate_bug_contest_board, proc {
  $PokemonGlobal.bug_contest_board ||= nil
})

# ── Server → client ────────────────────────────────────────────────────────────

NetworkClient.on('bug_contest_board') do |data|
  board = data['board']
  next unless board.is_a?(Array)
  $PokemonGlobal.bug_contest_board = board if $PokemonGlobal
  BugDays.receive(data['day'])
  BugContestBoard.receive(data)
  # If this was a qualifying score, congratulate the player
  if data['qualified'] == true && BugContestBoard.submitted
    BugContestBoard.submitted = false
    pbMessage(_INTL("Your score made it onto this month's Bug Contest board!"))
  end
end

# ── On login, request the current leaderboard ──────────────────────────────────

NetworkClient.on('auth_ok') do |_data|
  NetworkClient.send_msg({ action: 'bug_contest_scores_request' })
end

# ── The day's bugs (server: bugcontest.js today()) ────────────────────────────
#
# Hidden: nothing shows it but the National Park people's hints (World
# Chatter :bugday, park maps only). In judging (002_BugContest.rb pbJudge),
# for the player and every NPC alike:
#   the day's favorite bug:        + its level .. its level x2 (random)
#   the day's least favorite bug:  - its level
#   always:                        + the server's year, last 3 digits (2026 -> 26)
#   Blood Beedrill in the park when it ENDS: + 1..50 each (rolled separately)
# A blood boss caught as the entry scores nothing (the judge won't have it).
module BugDays
  PARK = [232, 233, 234, 429]   # where the hints are heard
  REFRESH_GAP = 30              # seconds between asks on entering the park
  @day = nil                    # { fav:, least:, year:, ends: (ms) }
  @year = nil                   # the server's year (kept once known)
  @asked_at = nil

  class << self
    def receive(d)
      return unless d.is_a?(Hash)
      @year = d['year'].to_i if d['year'].to_i > 0
      fav = d['fav'].to_s.to_sym
      least = d['least'].to_s.to_sym
      return unless GameData::Species.exists?(fav) && GameData::Species.exists?(least)
      @day = { fav: fav, least: least, ends: d['ends'].to_i }
    rescue StandardError
      nil
    end

    # today's pick, or nil (not heard from the server, or the day's over)
    def today
      return nil unless @day
      return nil if @day[:ends] > 0 && Time.now.to_f * 1000 >= @day[:ends]
      @day
    end

    def online?
      (NetworkClient.connected? rescue false) && (NetworkAuth.logged_in? rescue false)
    end

    # ask the server (the board answer carries the day)
    def refresh(force = false)
      return unless online?
      now = System.uptime
      return if !force && today && @asked_at
      return if !force && @asked_at && now - @asked_at < REFRESH_GAP
      @asked_at = now
      NetworkClient.send_msg({ action: 'bug_contest_scores_request' })
    rescue StandardError
      nil
    end

    def fav_name;   (d = today) ? GameData::Species.get(d[:fav]).name : "";   end
    def least_name; (d = today) ? GameData::Species.get(d[:least]).name : ""; end

    # a park chat about it (World Chatter): now and then, only in the park
    def chatty?(map_id = $game_map&.map_id)
      return false unless PARK.include?(map_id)
      refresh unless today   # (asks at most every REFRESH_GAP seconds)
      !today.nil? && rand < 0.5
    end

    # the day's favor for this caught bug
    def bonus(pkmn)
      d = today or return 0
      lvl = pkmn.level.to_i
      return lvl + rand(lvl + 1) if pkmn.species == d[:fav]   # lvl..lvl*2
      return -lvl if pkmn.species == d[:least]
      0
    end

    # the year's last 3 digits (the server's year; this PC's if never heard)
    def year_bonus
      (@year || Time.now.year) % 1000
    end

    # Blood Beedrill awake in the park as the contest ends
    def beedrill_here?
      return false unless defined?(BloodBeedrill) && BloodBeedrill.active?
      st = BloodBeedrill::WANDERER.instance_variable_get(:@state)
      st.is_a?(Hash) && st[:map_id] ? BLOOD_BEEDRILL_PARK.include?(st[:map_id]) : true
    rescue StandardError
      false
    end

    def blood?(pkmn)
      defined?(BLOOD_BOSS_SPECIES) && BLOOD_BOSS_SPECIES.include?(pkmn.species)
    rescue StandardError
      false
    end
  end
end

# a blood boss caught in its own battle during the contest: the judge hears of it
class Battle
  alias _bugdays_pbStorePokemon pbStorePokemon unless method_defined?(:_bugdays_pbStorePokemon)

  def pbStorePokemon(pkmn)
    if pbInBugContest? && BugDays.blood?(pkmn)
      pbBugContestState.blood_catch = pkmn.species rescue nil
    end
    _bugdays_pbStorePokemon(pkmn)
  end
end

EventHandlers.add(:on_enter_map, :bug_days_refresh, proc { |_old|
  BugDays.refresh if BugDays::PARK.include?($game_map.map_id)
})

# ── Submit score after a 1st-place finish ─────────────────────────────────────

class BugContestState
  alias __network_pbEnd pbEnd unless method_defined?(:__network_pbEnd)

  def pbEnd(interrupted = false)
    # Capture result before the state is cleared
    won_first = !interrupted && @places.any? && place == 0
    score     = won_first ? @places[0][2] : nil
    __network_pbEnd(interrupted)
    if won_first && score && NetworkAuth.logged_in?
      BugContestBoard.submitted = true
      NetworkClient.send_msg({
        action:       'bug_contest_score',
        score:        score,
        display_name: $player.name
      })
    end
  end
end

# ── Wall poster display ────────────────────────────────────────────────────────

# The board since the last payout (the server pays the top 3 on the 15th and
# starts it over). Left / Right: places 1-5 and 6-10.
module BugContestBoard
  @data = nil
  @fresh = false
  class << self
    attr_accessor :submitted
    attr_reader :data

    def receive(d)
      @data = d
      @fresh = true
    end

    def fetch
      @fresh = false
      NetworkClient.send_msg({ action: 'bug_contest_scores_request' })
      120.times do
        Graphics.update
        Input.update
        NetworkClient.update
        return @data if @fresh
      end
      nil
    rescue StandardError
      nil
    end
  end

  class Screen
    WHITE  = Color.new(248, 248, 248)
    GREY   = Color.new(170, 170, 190)
    GOLD   = Color.new(240, 205, 60)
    SILVER = Color.new(210, 215, 230)
    BRONZE = Color.new(215, 150, 95)
    SHADOW = Color.new(40, 40, 48)
    ROWS = 5

    def initialize(data)
      @data = data
      @board = (data['board'] || []).first(10)
    end

    def main
      @vp = Viewport.new(0, 0, Graphics.width, Graphics.height)
      @vp.z = 200_000
      @sprite = BitmapSprite.new(Graphics.width, Graphics.height, @vp)
      @page = 0
      draw
      loop do
        Graphics.update
        Input.update
        break if Input.trigger?(Input::BACK) || Input.trigger?(Input::USE)
        turn = Input.repeat?(Input::RIGHT) ? 1 : Input.repeat?(Input::LEFT) ? -1 : 0
        next if turn == 0 || pages < 2
        @page = (@page + turn) % pages
        pbPlayCursorSE
        draw
      end
      pbPlayDecisionSE
    ensure
      @sprite&.dispose
      @vp&.dispose
    end

    def pages = @board.length > ROWS ? 2 : 1

    def date(ms)
      t = Time.at(ms.to_i / 1000)
      "#{pbGetAbbrevMonthName(t.month)} #{t.day}"
    end

    def fit(b, text, max_w)
      return text if b.text_size(text).width <= max_w
      t = text.dup
      t = t[0...-1] while t.length > 1 && b.text_size("#{t}...").width > max_w
      "#{t}..."
    end

    def draw
      b = @sprite.bitmap
      b.clear
      w = Graphics.width
      h = Graphics.height
      b.fill_rect(0, 0, w, h, Color.new(14, 28, 18))
      b.fill_rect(0, 0, w, 30, Color.new(40, 70, 30))
      b.fill_rect(0, 30, w, 2, GOLD)
      pbSetSystemFont(b)
      pbDrawTextPositions(b, [[_INTL("Bug-Catching Contest"), w / 2, 4, :center, GOLD, SHADOW]])
      pbSetSmallFont(b)
      texts = []
      since = @data['since'].to_i > 0 ? _INTL("Since {1}", date(@data['since'])) : _INTL("This month")
      texts << [since, 8, 38, :left, GOLD, SHADOW]
      texts << [_INTL("< {1}/{2} >", @page + 1, pages), w - 8, 38, :right, GREY, SHADOW] if pages > 1
      b.fill_rect(4, 58, w - 8, (ROWS * 24) + 6, Color.new(30, 48, 34))
      rows = @board[@page * ROWS, ROWS] || []
      texts << [_INTL("Nobody yet. Win a contest to be first!"), 14, 64, :left, GREY, SHADOW] if rows.empty?
      medal = [GOLD, SILVER, BRONZE]
      rows.each_with_index do |r, j|
        place = (@page * ROWS) + j
        ry = 62 + (j * 24)
        pts = _INTL("{1} pts", r['score'].to_i)
        name_w = w - 28 - b.text_size(pts).width - 12
        col = medal[place] || WHITE
        texts << [fit(b, "#{place + 1}. #{r['name']}", name_w), 12, ry, :left, col, SHADOW]
        texts << [pts, w - 12, ry, :right, WHITE, SHADOW]
      end
      prizes = (@data['prizes'] || [10, 5, 1]).join(" / ")
      if @data['ends'].to_i > 0
        texts << [_INTL("Pays out {1}", date(@data['ends'])), w / 2, h - 46, :center, GREY, SHADOW]
      end
      texts << [_INTL("Top 3 win {1} tokens", prizes), w / 2, h - 24, :center, GREY, SHADOW]
      pbDrawTextPositions(b, texts)
    end
  end
end

def pbShowBugContestLeaderboard
  online = (NetworkClient.connected? rescue false) && (NetworkAuth.logged_in? rescue false)
  data = online ? BugContestBoard.fetch : nil
  # offline (or no answer): the last board this save saw
  data ||= BugContestBoard.data || { 'board' => ($PokemonGlobal.bug_contest_board || []) }
  pbFadeOutIn { BugContestBoard::Screen.new(data).main }
end
