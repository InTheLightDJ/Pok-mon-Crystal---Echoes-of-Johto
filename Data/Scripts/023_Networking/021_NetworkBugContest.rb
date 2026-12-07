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
