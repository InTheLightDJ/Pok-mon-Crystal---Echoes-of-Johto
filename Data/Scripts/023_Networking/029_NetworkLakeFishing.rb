#===============================================================================
# NetworkLakeFishing
#
# Caches the Lake of Rage Fishing Contest leaderboard (the top 10 total
# weights in lbs since the last payout: the server pays the top 3 on the 15th
# and starts it over) and shows a congratulations message when the player's
# own haul makes it (the server sends qualified: true only to them). The
# actual minigame lives in 017_Minigames/LakeFishingMinigame.rb; this file is
# the network glue and the board screen, like 021_NetworkBugContest.rb.
#
# Wall poster / NPC script:  pbShowLakeFishingLeaderboard
#===============================================================================

class PokemonGlobalMetadata
  attr_accessor :lake_fishing_board   # Array of { 'name' => str, 'score' => int }
end

EventHandlers.add(:on_new_game, :init_lake_fishing_board, proc {
  $PokemonGlobal.lake_fishing_board = nil
})

EventHandlers.add(:on_load, :migrate_lake_fishing_board, proc {
  $PokemonGlobal.lake_fishing_board ||= nil
})

# ── Server → client ────────────────────────────────────────────────────────────

NetworkClient.on('lake_fishing_board') do |data|
  board = data['board']
  next unless board.is_a?(Array)
  $PokemonGlobal.lake_fishing_board = board if $PokemonGlobal
  LakeFishingBoard.receive(data)
  if data['qualified'] == true
    pbMessage(_INTL("Your haul made it onto this month's Lake of Rage board!"))
  end
end

# ── Wall poster / NPC display ──────────────────────────────────────────────────

# The board since the last payout. Left / Right: places 1-5 and 6-10.
module LakeFishingBoard
  @data = nil
  @fresh = false
  class << self
    attr_reader :data

    def receive(d)
      @data = d
      @fresh = true
    end

    def fetch
      @fresh = false
      NetworkClient.send_msg({ action: 'lake_fishing_scores_request' })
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
    GREY   = Color.new(170, 180, 200)
    GOLD   = Color.new(240, 205, 60)
    SILVER = Color.new(210, 215, 230)
    BRONZE = Color.new(215, 150, 95)
    SHADOW = Color.new(30, 36, 52)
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
      b.fill_rect(0, 0, w, h, Color.new(12, 22, 40))
      b.fill_rect(0, 0, w, 30, Color.new(28, 56, 96))
      b.fill_rect(0, 30, w, 2, GOLD)
      pbSetSystemFont(b)
      pbDrawTextPositions(b, [[_INTL("Lake of Rage Anglers"), w / 2, 4, :center, GOLD, SHADOW]])
      pbSetSmallFont(b)
      texts = []
      since = @data['since'].to_i > 0 ? _INTL("Since {1}", date(@data['since'])) : _INTL("This month")
      texts << [since, 8, 38, :left, GOLD, SHADOW]
      texts << [_INTL("< {1}/{2} >", @page + 1, pages), w - 8, 38, :right, GREY, SHADOW] if pages > 1
      b.fill_rect(4, 58, w - 8, (ROWS * 24) + 6, Color.new(24, 40, 66))
      rows = @board[@page * ROWS, ROWS] || []
      texts << [_INTL("Nobody yet. Cast a line to be first!"), 14, 64, :left, GREY, SHADOW] if rows.empty?
      medal = [GOLD, SILVER, BRONZE]
      rows.each_with_index do |r, j|
        place = (@page * ROWS) + j
        ry = 62 + (j * 24)
        lbs = _INTL("{1} lbs", r['score'].to_i)
        name_w = w - 28 - b.text_size(lbs).width - 12
        col = medal[place] || WHITE
        texts << [fit(b, "#{place + 1}. #{r['name']}", name_w), 12, ry, :left, col, SHADOW]
        texts << [lbs, w - 12, ry, :right, WHITE, SHADOW]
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

def pbShowLakeFishingLeaderboard
  online = (NetworkClient.connected? rescue false) && (NetworkAuth.logged_in? rescue false)
  data = online ? LakeFishingBoard.fetch : nil
  # offline (or no answer): the last board this save saw
  data ||= LakeFishingBoard.data || { 'board' => ($PokemonGlobal.lake_fishing_board || []) }
  pbFadeOutIn { LakeFishingBoard::Screen.new(data).main }
end
