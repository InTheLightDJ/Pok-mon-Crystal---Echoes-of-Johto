#===============================================================================
# Blackjack - up to 4 players at a table, together against the house
# (server: handlers/blackjack.js). The cards are Poke Poker's
# (Graphics/Plugins/Poke Poker/card1-52, backcard).
#
# From an event, one per seat (each seat takes one player; table: any number,
# each table is its own game):
#   Script: pbBlackjack(1)        seat 1 at table 1
#   Script: pbBlackjack(2)        seat 2 ...
#   Script: pbBlackjack(3)
#   Script: pbBlackjack(4)
#   Script: pbBlackjack(1, 2)     seat 1 at table 2
#
# A round: everyone seated bets (10-200 Coins; 30 seconds, then a 10 Coin bet
# is made for them, or they sit out if they can't cover it). Then everyone
# plays their hand at once: Hit / Stand / Split (a pair, once). 30 seconds a
# move, then it hits for them until they bust. The house turns its card over
# and draws until it beats the best hand still in. Win 1:1, Blackjack 3:2,
# a tie gets the bet back. Someone who sits down mid-round waits for the next.
#
#   Left/Right: change the bet (Up/Down: by 50) or pick a move
#   C: bet / do it      B: leave the table (a bet on the table is lost)
#===============================================================================
module Blackjack
  MIN_BET = 10
  MAX_BET = 200
  GFX     = "Graphics/Plugins/Poke Poker/"

  def self.online?
    defined?(NetworkAuth) && NetworkAuth.logged_in? && NetworkClient.connected?
  end

  def self.rank(c); ((c - 1) % 13) + 2; end
  def self.value(c); r = rank(c); r == 14 ? 11 : [r, 10].min; end
end

def pbBlackjack(seat = 1, table = 1)
  seat = seat.to_i
  table = table.to_i
  if !$bag.has?(:COINCASE)
    pbMessage(_INTL("It's a Blackjack table. You need a Coin Case to play."))
  elsif $player.coins < Blackjack::MIN_BET
    pbMessage(_INTL("The smallest bet is {1} Coins.\nYou don't have enough Coins to play!", Blackjack::MIN_BET))
  elsif !Blackjack.online?
    pbMessage(_INTL("The dealer only deals to players who are online."))
  else
    result = nil
    cb = NetworkClient.on("blackjack_sit_result") { |d| result = d }
    NetworkClient.send_msg({ action: "blackjack_sit", table: table, seat: seat, coins: $player.coins })
    300.times { Graphics.update; Input.update; NetworkClient.update; break if result }
    NetworkClient.remove("blackjack_sit_result", cb)
    if !result
      pbMessage(_INTL("The table couldn't reach the server."))
    elsif !result["ok"]
      pbMessage(_INTL("Someone is already sitting in that seat."))
    else
      pbFadeOutIn { BlackjackTable.new(table, seat).main }
      return true
    end
  end
  false
end

class BlackjackTable
  W = 320
  H = 288
  SEAT_W = 157
  SEAT_H = 90
  BASE   = Color.new(248, 248, 248)
  SHADOW = Color.new(40, 72, 40)
  GOLD   = Color.new(248, 216, 80)
  RED    = Color.new(248, 112, 96)
  GREEN  = Color.new(144, 248, 144)
  GREY   = Color.new(176, 192, 176)
  RESULT = { "win" => [_INTL("WIN"), GREEN], "blackjack" => [_INTL("BLACKJACK!"), GOLD],
             "push" => [_INTL("PUSH"), BASE], "lose" => [_INTL("LOSE"), RED], "bust" => [_INTL("BUST"), RED] }

  def initialize(table, seat)
    @table = table
    @seat  = seat - 1
    @state = nil
    @state_at = 0
    @bet = Blackjack::MIN_BET
    @bet_sent = false
    @move = 0
    @acted = nil
    @confirm_leave = false
    @note = nil          # [text, color] for the bottom bar
    @last_phase = nil
    @done = false
    @cards = {}
    @dirty = true
  end

  def main
    @viewport = Viewport.new(0, 0, W, H)
    @viewport.z = 99999
    @felt = BitmapSprite.new(W, H, @viewport)
    @felt.bitmap.fill_rect(0, 0, W, H, Color.new(120, 168, 120))
    @felt.bitmap.fill_rect(3, 3, W - 6, H - 6, Color.new(56, 112, 56))
    @overlay = BitmapSprite.new(W, H, @viewport)
    pbSetSmallFont(@overlay.bitmap)
    @cbs = {
      "blackjack_state"        => NetworkClient.on("blackjack_state") { |d| got_state(d) },
      "blackjack_bet_result"   => NetworkClient.on("blackjack_bet_result") { |d| got_bet(d) },
      "blackjack_split_result" => NetworkClient.on("blackjack_split_result") { |d| got_split(d) },
      "blackjack_payout"       => NetworkClient.on("blackjack_payout") { |d| got_payout(d) },
    }
    # (the state sent when we sat down came before these were listening)
    NetworkClient.send_msg({ action: "blackjack_look", table: @table })
    loop do
      Graphics.update
      Input.update
      NetworkClient.update
      unless Blackjack.online?
        @note = [_INTL("Lost the connection to the table."), RED]
        draw
        60.times { Graphics.update }
        break
      end
      handle_input
      break if @done
      draw if @dirty || Graphics.frame_count % 10 == 0
    end
  ensure
    NetworkClient.send_msg({ action: "blackjack_leave", table: @table }) rescue nil
    @cbs&.each { |ev, cb| NetworkClient.remove(ev, cb) }
    @cards.each_value(&:dispose)
    @overlay&.dispose
    @felt&.dispose
    @viewport&.dispose
  end

  #-----------------------------------------------------------------------------
  # From the server
  #-----------------------------------------------------------------------------
  def got_state(d)
    return unless d["table"].to_i == @table
    @state = d
    @state_at = System.uptime
    if d["phase"] != @last_phase
      if d["phase"] == "betting"
        @bet_sent = false
        @note = nil
        @bet = @bet.clamp(Blackjack::MIN_BET, [[Blackjack::MAX_BET, $player.coins].min, Blackjack::MIN_BET].max)
        NetworkClient.send_msg({ action: "blackjack_coins", table: @table, coins: $player.coins })
      end
      @last_phase = d["phase"]
    end
    @acted = nil
    @dirty = true
  end

  def got_bet(d)
    if d["ok"]
      $player.coins -= d["amount"].to_i
      @bet_sent = true
      @note = [d["forced"] ? _INTL("Time's up! {1} Coins were bet for you.", d["amount"].to_i) : nil, GOLD] if d["forced"]
    else
      @bet_sent = false
      @note = [_INTL("That bet can't be made now."), RED]
    end
    @dirty = true
  end

  def got_split(d)
    $player.coins -= d["amount"].to_i if d["ok"]
    @note = [_INTL("You can't split that."), RED] unless d["ok"]
    @dirty = true
  end

  def got_payout(d)
    amount = d["amount"].to_i
    net = d["net"].to_i
    $player.coins = [$player.coins + amount, Settings::MAX_COINS].min
    pbSEPlay("Slots coin") if amount > 0
    @note = if net > 0 then [_INTL("You won {1} Coins!", net), GREEN]
            elsif net == 0 then [_INTL("You got your bet back."), BASE]
            else [_INTL("You lost {1} Coins.", -net), RED]
            end
    @dirty = true
  end

  #-----------------------------------------------------------------------------
  # Me
  #-----------------------------------------------------------------------------
  def me; @state && @state["seats"][@seat]; end
  def phase; @state ? @state["phase"] : "waiting"; end

  def can_bet?
    phase == "betting" && me && !me["in_round"] && !@bet_sent && $player.coins >= Blackjack::MIN_BET
  end

  def my_hand
    return nil unless phase == "playing" && me && me["in_round"] && me["active"].to_i >= 0
    me["hands"][me["active"].to_i]
  end

  def moves
    h = my_hand or return []
    list = [[:hit, _INTL("Hit")], [:stand, _INTL("Stand")]]
    c = h["cards"]
    if me["hands"].length == 1 && c.length == 2 && Blackjack.value(c[0]) == Blackjack.value(c[1]) &&
       $player.coins >= h["bet"].to_i
      list << [:split, _INTL("Split")]
    end
    list
  end

  # seconds left on the clock that matters to me
  def seconds_left
    return nil unless @state
    ms = (phase == "playing" && me && me["in_round"]) ? me["deadline_ms"].to_i : @state["deadline_ms"].to_i
    return nil if ms <= 0
    [(ms / 1000.0 - (System.uptime - @state_at)).ceil, 0].max
  end

  #-----------------------------------------------------------------------------
  # Input
  #-----------------------------------------------------------------------------
  def handle_input
    if @confirm_leave
      if Input.trigger?(Input::USE)
        @done = true
      elsif Input.trigger?(Input::BACK)
        @confirm_leave = false
        @dirty = true
      end
      return
    end
    if Input.trigger?(Input::BACK)
      pbPlayCancelSE
      @confirm_leave = true
      @dirty = true
      return
    end
    if can_bet?
      top = [[Blackjack::MAX_BET, $player.coins].min, Blackjack::MIN_BET].max
      old = @bet
      @bet += 10 if Input.repeat?(Input::RIGHT)
      @bet -= 10 if Input.repeat?(Input::LEFT)
      @bet += 50 if Input.repeat?(Input::UP)
      @bet -= 50 if Input.repeat?(Input::DOWN)
      @bet = @bet.clamp(Blackjack::MIN_BET, top)
      if @bet != old
        pbPlayCursorSE
        @dirty = true
      end
      if Input.trigger?(Input::USE)
        pbPlayDecisionSE
        @bet_sent = true
        NetworkClient.send_msg({ action: "blackjack_bet", table: @table, amount: @bet })
        @dirty = true
      end
    elsif my_hand && @acted.nil?
      list = moves
      @move = @move.clamp(0, list.length - 1)
      if Input.trigger?(Input::RIGHT) && @move < list.length - 1
        @move += 1
        pbPlayCursorSE
        @dirty = true
      elsif Input.trigger?(Input::LEFT) && @move > 0
        @move -= 1
        pbPlayCursorSE
        @dirty = true
      elsif Input.trigger?(Input::USE)
        pbPlayDecisionSE
        @acted = list[@move][0]
        NetworkClient.send_msg({ action: "blackjack_action", table: @table, move: @acted.to_s })
        @move = 0
        @dirty = true
      end
    end
  end

  #-----------------------------------------------------------------------------
  # Drawing
  #-----------------------------------------------------------------------------
  def card_bitmap(c)
    key = c.to_i
    @cards[key] ||= Bitmap.new(Blackjack::GFX + (key <= 0 ? "backcard" : "card#{key}"))
  end

  # a hand's cards left to right in a space `w` wide (closer together if needed)
  def draw_cards(b, cards, x, y, w)
    n = cards.length
    return if n == 0
    step = n > 1 ? ((w - 32) / (n - 1)).clamp(4, 14) : 0
    cards.each_with_index do |c, i|
      bmp = card_bitmap(c)
      b.blt(x + i * step, y, bmp, bmp.rect)
    end
  end

  def text(list)
    pbDrawTextPositions(@overlay.bitmap, list)
  end

  def draw
    @dirty = false
    b = @overlay.bitmap
    b.clear
    draw_dealer(b)
    4.times { |i| draw_seat(b, i) }
    draw_bar(b)
  end

  def draw_dealer(b)
    d = @state && @state["dealer"]
    cards = d ? d["cards"] : []
    label = _INTL("HOUSE")
    label += "  #{d['total']}" if d && !cards.empty?
    text([[label, W / 2, 4, :center, GOLD, SHADOW]])
    w = cards.empty? ? 0 : [32 + (cards.length - 1) * 14, 140].min
    draw_cards(b, cards, (W - w) / 2, 20, w) unless cards.empty?
    secs = seconds_left
    if secs && %w[betting playing].include?(phase)
      text([[_INTL("{1}s", secs), W - 8, 4, :right, secs <= 5 ? RED : BASE, SHADOW]])
    end
    text([[_INTL("Table {1}", @table), 8, 4, :left, GREY, SHADOW]])
  end

  def draw_seat(b, i)
    x0 = 2 + (i % 2) * (SEAT_W + 2)
    y0 = 72 + (i / 2) * (SEAT_H + 4)
    mine = i == @seat
    border = mine ? GOLD : Color.new(96, 152, 96)
    b.fill_rect(x0, y0, SEAT_W, SEAT_H, border)
    b.fill_rect(x0 + 1, y0 + 1, SEAT_W - 2, SEAT_H - 2, Color.new(48, 96, 48))
    s = @state && @state["seats"][i]
    unless s
      text([[_INTL("Seat {1}: empty", i + 1), x0 + 4, y0 + 2, :left, GREY, SHADOW]])
      return
    end
    text([["#{i + 1} #{s['username']}", x0 + 4, y0 + 2, :left, mine ? GOLD : BASE, SHADOW]])
    hands = s["hands"] || []
    bet = hands.sum { |h| h["bet"].to_i }
    bet = s["bet"].to_i if bet == 0
    text([[_INTL("Bet {1}", bet), x0 + SEAT_W - 4, y0 + 2, :right, BASE, SHADOW]]) if bet > 0
    if hands.empty?
      status = if s["waiting"] then _INTL("Waiting for the next round")
               elsif phase == "betting" then (s["in_round"] ? _INTL("Bet placed") : _INTL("Betting..."))
               else _INTL("Sitting out")
               end
      text([[status, x0 + 4, y0 + 20, :left, GREY, SHADOW]])
      return
    end
    hw = (SEAT_W - 8) / hands.length
    hands.each_with_index do |h, j|
      hx = x0 + 4 + j * hw
      active = phase == "playing" && s["active"].to_i == j
      line = h["blackjack"] ? _INTL("21 BJ") : h["total"].to_s
      line = "#{line}  #{RESULT[h['result']][0]}" if h["result"] && RESULT[h["result"]]
      color = h["result"] && RESULT[h["result"]] ? RESULT[h["result"]][1] : (h["bust"] ? RED : (active ? GOLD : BASE))
      text([[line, hx, y0 + 18, :left, color, SHADOW]])
      draw_cards(b, h["cards"], hx, y0 + 38, hw - 4)
      b.fill_rect(hx, y0 + 87, hw - 6, 2, GOLD) if active
    end
  end

  def draw_bar(b)
    y = H - 22
    b.fill_rect(0, y - 2, W, 24, Color.new(24, 56, 24))
    coins = _INTL("Coins {1}", $player.coins.to_s_formatted)
    text([[coins, W - 6, y + 2, :right, GOLD, SHADOW]])
    if @confirm_leave
      lost = me && me["in_round"] && %w[betting playing dealer].include?(phase)
      text([[lost ? _INTL("Leave? Your bet is lost. C:Yes B:No") : _INTL("Leave the table? C:Yes B:No"),
             6, y + 2, :left, RED, SHADOW]])
    elsif can_bet?
      text([[_INTL("Bet: < {1} >  C:Bet  B:Leave", @bet), 6, y + 2, :left, BASE, SHADOW]])
    elsif my_hand && @acted.nil?
      x = 6
      moves.each_with_index do |(_, name), k|
        text([[(k == @move ? ">" : " ") + name, x, y + 2, :left, k == @move ? GOLD : BASE, SHADOW]])
        x += 52
      end
    elsif @note && @note[0]
      text([[@note[0], 6, y + 2, :left, @note[1], SHADOW]])
    else
      msg = case phase
            when "waiting" then _INTL("Waiting for players...")
            when "betting" then (me && me["in_round"] ? _INTL("Waiting for the other bets...") :
                                   _INTL("You need {1} Coins to bet.", Blackjack::MIN_BET))
            when "playing" then (me && me["in_round"] ? _INTL("Waiting for the others...") : _INTL("Waiting for the next round..."))
            when "dealer"  then _INTL("The house is drawing...")
            else _INTL("Next round soon...")
            end
      text([[msg, 6, y + 2, :left, GREY, SHADOW]])
    end
  end
end
