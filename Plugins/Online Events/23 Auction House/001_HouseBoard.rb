#===============================================================================
# "Who's in the House": the Auction House's board (server: handlers/auction_house.js)
#
# An event with a Script command:  pbAuctionHouseBoard
#
# Shows the regulars bidding today (2-5 each morning, one may come, go or swap
# every 3 hours): their style, what's left of today's budget, what they love
# and hate, and what they've bought. Levels climb through the month (budget
# up to 5x at Lv.100) and go back to 1 on the 1st. The lot up now and its clock tick along at
# the top; it refreshes itself every few seconds. Up/Down picks a regular.
#===============================================================================
module AuctionHouseBoard
  REFRESH_SECONDS = 5
  STYLE_NAMES = { "eager" => "Eager", "casual" => "Casual", "jumper" => "Jumper",
                  "sniper" => "Sniper", "stubborn" => "Stubborn" }

  @data = nil
  @got_at = 0

  class << self
    attr_reader :data, :got_at

    def receive(d)
      @data = d
      @got_at = System.uptime
    end

    def online?
      (NetworkClient.connected? rescue false) && (NetworkAuth.logged_in? rescue false)
    end

    def request
      NetworkClient.send_msg({ action: "auction_house_board" })
    end

    def fetch
      @data = nil
      request
      120.times do
        Graphics.update
        Input.update
        NetworkClient.update
        return @data if @data
      end
      nil
    rescue StandardError
      nil
    end

    def show
      unless online?
        pbMessage(_INTL("Connect to the server to see who's in the Auction House."))
        return
      end
      unless fetch
        pbMessage(_INTL("The board couldn't be loaded. Try again in a moment."))
        return
      end
      pbFadeOutIn { Screen.new.main }
    end
  end

  class Screen
    WHITE  = Color.new(248, 248, 248)
    GREY   = Color.new(170, 170, 190)
    GOLD   = Color.new(240, 205, 60)
    GREEN  = Color.new(120, 230, 120)
    RED    = Color.new(235, 110, 110)
    SHADOW = Color.new(40, 40, 48)
    ROW_H  = 20
    ROWS   = 6

    def main
      @vp = Viewport.new(0, 0, Graphics.width, Graphics.height)
      @vp.z = 200_000
      @sprite = BitmapSprite.new(Graphics.width, Graphics.height, @vp)
      @index = 0
      @last_draw = nil
      @asked_at = System.uptime
      draw
      loop do
        Graphics.update
        Input.update
        NetworkClient.update
        break if Input.trigger?(Input::BACK) || Input.trigger?(Input::USE)
        n = members.length
        if n > 1 && Input.repeat?(Input::DOWN)
          @index = (@index + 1) % n
          pbPlayCursorSE
          draw
        elsif n > 1 && Input.repeat?(Input::UP)
          @index = (@index - 1) % n
          pbPlayCursorSE
          draw
        end
        if System.uptime - @asked_at >= REFRESH_SECONDS
          @asked_at = System.uptime
          AuctionHouseBoard.request
        end
        # the clock ticks once a second (and new data shows when it lands)
        stamp = [seconds_shown, AuctionHouseBoard.got_at]
        draw if stamp != @last_draw
      end
      pbPlayDecisionSE
    ensure
      @sprite&.dispose
      @vp&.dispose
    end

    def data    = AuctionHouseBoard.data || {}
    def members = data["members"] || []

    # seconds left on whichever clock is showing, counted down locally
    def seconds_shown
      gone = (System.uptime - AuctionHouseBoard.got_at).floor
      base = data["active"] ? data["time_left"].to_i : data["next_in"].to_i
      [base - gone, 0].max
    end

    def clock(s)
      s = [s.to_i, 0].max
      return sprintf("%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60) if s >= 3600
      sprintf("%d:%02d", s / 60, s % 60)
    end

    def fit(b, text, max_w)
      return text if b.text_size(text).width <= max_w
      t = text.dup
      t = t[0...-1] while t.length > 1 && b.text_size("#{t}...").width > max_w
      "#{t}..."
    end

    def draw
      @last_draw = [seconds_shown, AuctionHouseBoard.got_at]
      @index = 0 if @index >= members.length
      b = @sprite.bitmap
      b.clear
      w = Graphics.width
      b.fill_rect(0, 0, w, Graphics.height, Color.new(18, 14, 28))
      b.fill_rect(0, 0, w, 26, Color.new(60, 44, 20))
      b.fill_rect(0, 26, w, 2, GOLD)
      pbSetSystemFont(b)
      pbDrawTextPositions(b, [[_INTL("Who's in the House"), w / 2, 2, :center, GOLD, SHADOW]])
      pbSetSmallFont(b)
      texts = []
      draw_lot(b, texts, w)
      draw_members(b, texts, w)
      draw_detail(b, texts, w)
      changes = data["change_in"].to_i - (System.uptime - AuctionHouseBoard.got_at).floor
      texts << [_INTL("New faces in {1}", clock(changes)), 8, 268, :left, GREY, SHADOW]
      pbDrawTextPositions(b, texts)
    end

    def draw_lot(b, texts, w)
      if data["active"]
        texts << [fit(b, _INTL("Now: {1}", data["lot"].to_s), w - 16), 8, 30, :left, WHITE, SHADOW]
        bid = data["bidder"] ? _INTL("Bid: {1} ({2})", data["current_bid"].to_i, data["bidder"]) : _INTL("No bids yet")
        left = seconds_shown
        texts << [fit(b, bid, w - 100), 8, 48, :left, GREY, SHADOW]
        texts << [_INTL("{1} left", clock(left)), w - 8, 48, :right, (left <= 30 ? RED : GOLD), SHADOW]
      else
        texts << [_INTL("Between sales"), 8, 30, :left, WHITE, SHADOW]
        texts << [_INTL("Next sale in {1}", clock(seconds_shown)), w - 8, 48, :right, GOLD, SHADOW]
      end
    end

    def draw_members(b, texts, w)
      top = 68
      b.fill_rect(4, top, w - 8, (ROWS * ROW_H) + 4, Color.new(40, 34, 58))
      if members.empty?
        texts << [_INTL("Nobody's here right now"), 14, top + 4, :left, GREY, SHADOW]
        return
      end
      members.first(ROWS).each_with_index do |m, i|
        y = top + 2 + (i * ROW_H)
        b.fill_rect(6, y, w - 12, ROW_H, Color.new(78, 62, 110)) if i == @index
        name_col = case m["mood"]
                   when "fav"   then GREEN
                   when "least" then GREY
                   else m["big"] ? GOLD : WHITE
                   end
        texts << [fit(b, m["name"].to_s, 74), 12, y + 1, :left, name_col, SHADOW]
        lv = m["level"].to_i
        texts << [_INTL("Lv.{1}", lv), 88, y + 1, :left, (lv >= 100 ? GOLD : GREY), SHADOW] if lv > 0
        texts << [STYLE_NAMES[m["style"]] || m["style"].to_s, 136, y + 1, :left, GREY, SHADOW]
        money = _INTL("{1}/{2}", m["left"].to_i, m["budget"].to_i)
        texts << [money, w - 12, y + 1, :right, (m["left"].to_i <= 0 ? RED : WHITE), SHADOW]
      end
    end

    def draw_detail(b, texts, w)
      m = members[@index]
      return unless m
      b.fill_rect(0, 194, w, 1, GOLD)
      style = "#{STYLE_NAMES[m['style']] || m['style']}: #{m['style_desc']}"
      style += _INTL(" (big spender)") if m["big"]
      texts << [fit(b, style, w - 16), 8, 198, :left, WHITE, SHADOW]
      texts << [fit(b, _INTL("Loves: {1}", m["fav"]), w - 16), 8, 216, :left, GREEN, SHADOW]
      texts << [fit(b, _INTL("Hates: {1}", m["least"]), w - 16), 8, 232, :left, RED, SHADOW]
      bought = (m["bought"] || []).reverse.map { |x| "#{x['item']} (#{x['price']})" }
      line = if bought.empty?
               _INTL("Hasn't bought anything today")
             else
               _INTL("Bought {1} today: {2}", m["bought_count"].to_i, bought.join(", "))
             end
      texts << [fit(b, line, w - 16), 8, 250, :left, GREY, SHADOW]
    end
  end
end

NetworkClient.on("auction_house_board") { |d| AuctionHouseBoard.receive(d) } if defined?(NetworkClient)

def pbAuctionHouseBoard
  AuctionHouseBoard.show
end
