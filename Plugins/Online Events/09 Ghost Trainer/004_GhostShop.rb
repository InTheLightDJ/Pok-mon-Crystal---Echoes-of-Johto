#===============================================================================
# The ghosts' shop (server: handlers/ghost_shop.js, ghost_helper.js)
#
# "Hey Ghost Guy, can you sell me stuff?" / "hey ghosty can I buy stuff from
# you" / "hey ghost girl got anything under the hood?": the ghost floats over,
# and once beside the player the server sends ghost_shop { who, hour, speech,
# items: [[ID, price, base price, % off, limit, left]...] }. The shop opens as
# soon as the player is free (not in a message, menu, event or battle).
#
# 4-5 items, new every hour, each ghost their own. Paid with the game's money.
# Each item has a limit per player per hour; the server counts: before each buy
# the game asks (ghost_shop_buy) and only takes the money if it says yes.
#
# "Can I have a free item?": one an hour; the ghost floats over the same way and
# the server sends ghost_gift { who, item, name, speech }, given when free.
#===============================================================================
module GhostShop
  WAIT = 300          # frames to wait for the server's yes or no (5 s)

  @pending = nil
  @gifts   = []      # ghost_gift packets waiting to be handed over (favors can send a few at once)
  @replies = {}

  class << self
    def offer(d)
      @pending = d if d.is_a?(Hash) && d["items"].is_a?(Array)
    end

    def gift(d)
      @gifts << d if d.is_a?(Hash) && d["item"]
    end

    def got(d)
      @replies[d["req"].to_s] = d if d.is_a?(Hash) && d["req"]
    end

    def ghost_name(who)
      who == "girl" ? _INTL("Ghost Girl") : _INTL("Ghost Guy")
    end

    # the chat's emoji don't draw in the game's font
    def plain(text)
      text.to_s.gsub(/[\u{1F000}-\u{1FFFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}\u{200D}]/, "").gsub(/ {2,}/, " ").strip
    end

    def free?
      $scene.is_a?(Scene_Map) && !$game_temp.player_transferring && !$game_temp.in_battle &&
        !$game_temp.message_window_showing && !$game_temp.in_menu &&
        !$game_system.map_interpreter.running? && !$game_player.move_route_forcing
    end

    def tick
      return unless (@pending || @gifts.any?) && free?
      return give(@gifts.shift) if @gifts.any?
      d = @pending
      @pending = nil
      open(d)
    end

    def give(d)
      name = ghost_name(d["who"].to_s == "girl" ? "girl" : "guy")
      item = d["item"].to_s.to_sym
      return unless GameData::Item.exists?(item)
      speech = plain(d["speech"])
      pbMessage(_INTL("{1}: {2}", name, speech)) unless speech.empty?
      qty = [d["qty"].to_i, 1].max
      pbMessage(_INTL("{1}: Your Bag's full! I'll keep it, then.", name)) unless pbReceiveItem(item, qty)
    rescue StandardError => e
      echoln("[GhostShop] gift: #{e.class}: #{e.message}") if $DEBUG
    end

    def open(d)
      who   = d["who"].to_s == "girl" ? "girl" : "guy"
      name  = ghost_name(who)
      stock = []
      info  = {}
      (d["items"] || []).each do |id, price, base, off, limit, left|
        item = id.to_s.to_sym
        next unless GameData::Item.exists?(item)
        stock << item
        info[item] = { price: price.to_i, base: base.to_i, off: off.to_i, limit: limit.to_i, left: left.to_i }
      end
      if stock.empty?
        pbMessage(_INTL("{1}: Huh... my bag's empty. Come back next hour!", name))
        return
      end
      speech = plain(d["speech"])
      pbMessage(_INTL("{1}: {2}", name, speech)) unless speech.empty?
      mins = (d["ends_in"].to_i / 60.0).ceil
      pbMessage(_INTL("{1}: New stuff in {2} min. Every item has a limit, so choose wisely.", name, mins)) if mins > 0
      $game_temp.clear_mart_prices
      info.each { |item, i| $game_temp.mart_prices[item] = [i[:price], -1] }
      scene  = PokemonMart_Scene.new
      screen = GhostShopScreen.new(scene, stock, who, d["hour"].to_i, info)
      screen.pbBuyScreen
      $game_temp.clear_mart_prices
      pbMessage(_INTL("{1}: {2}", name, who == "girl" ? _INTL("Bye bye~ come back next hour!") : _INTL("Pleasure doing business. You never saw me.")))
    rescue StandardError => e
      $game_temp.clear_mart_prices rescue nil
      echoln("[GhostShop] #{e.class}: #{e.message}") if $DEBUG
    end

    # may I buy qty of item? => the reply hash, or nil (no answer)
    def ask(msg)
      return nil unless (NetworkClient.connected? rescue false)
      req = "#{Time.now.to_i.to_s(36)}#{rand(36**5).to_s(36)}"
      NetworkClient.send_msg(msg.merge(req: req))
      WAIT.times do
        Graphics.update
        Input.update
        NetworkClient.update
        return @replies.delete(req) if @replies.key?(req)
      end
      nil
    rescue StandardError => e
      echoln("[GhostShop] #{e.message}") if $DEBUG
      nil
    end
  end
end

# the shop's item details: the description says what's off and how many are left
class GhostShopAdapter < PokemonMartAdapter
  def initialize(info)
    super()
    @info = info
  end

  def getDescription(item)
    i = @info[item]
    return super unless i
    left = if i[:left] < 0 then _INTL("No limit.")
           elsif i[:left] > 0 then _INTL("{1} left for you this hour.", i[:left])
           else _INTL("Sold out for you this hour.")
           end
    _INTL("{1}% off (was ${2}). {3}\n{4}", i[:off], i[:base].to_s_formatted, left, super)
  end
end

class GhostShopScreen < PokemonMartScreen
  def initialize(scene, stock, who, hour, info)
    super(scene, stock)
    @who     = who
    @hour    = hour
    @info    = info
    @adapter = GhostShopAdapter.new(info)
  end

  def pbBuyScreen
    @scene.pbStartBuyScene(@stock, @adapter)
    loop do
      item = @scene.pbChooseBuyItem
      break if !item
      info  = @info[item] || { left: 0 }
      name  = @adapter.getName(item)
      names = @adapter.getNamePlural(item)
      price = @adapter.getPrice(item)
      unlimited = info[:left] < 0
      if info[:left] == 0
        pbDisplayPaused(_INTL("That's all the {1} you get this hour. Come back next hour!", names))
        next
      end
      if @adapter.getMoney < price
        pbDisplayPaused(_INTL("You don't have enough money."))
        next
      end
      most = [@adapter.getMoney / [price, 1].max, Settings::BAG_MAX_PER_SLOT].min
      most = [most, info[:left]].min unless unlimited
      ask  = unlimited ? _INTL("How many {1}?", names) : _INTL("How many {1}? (up to {2})", names, info[:left])
      qty = most <= 1 ? 1 : @scene.pbChooseNumber(ask, item, most)
      next if qty <= 0
      total = price * qty
      next unless pbConfirm(qty > 1 ? _INTL("You want {1} {2}. They'll be ${3}.", qty, names, total.to_s_formatted)
                                    : _INTL("You want {1} {2}. That will be ${3}.", qty, name, total.to_s_formatted))
      if @adapter.getMoney < total
        pbDisplayPaused(_INTL("You don't have enough money."))
        next
      end
      unless $bag.can_add?(item, qty)
        pbDisplayPaused(_INTL("You have no room in your Bag."))
        next
      end
      d = GhostShop.ask({ action: "ghost_shop_buy", who: @who, hour: @hour, item: item.to_s, qty: qty })
      if d.nil?
        pbDisplayPaused(_INTL("The ghost went quiet... the server didn't answer. Try again in a moment."))
        next
      end
      if d["event"] != "ghost_shop_ok"
        info[:left] = d["left"].to_i
        pbDisplayPaused(GhostShop.plain(d["reason"]))
        break if d["stale"]
        @scene.pbRefresh rescue nil
        next
      end
      info[:left] = d["left"].to_i
      $bag.add(item, qty)
      @adapter.setMoney(@adapter.getMoney - total)
      $stats.money_spent_at_marts += total rescue nil
      $stats.mart_items_bought += qty rescue nil
      pbDisplayPaused(_INTL("Here you go. Don't tell anyone where you got it.")) { pbSEPlay("Mart buy item") }
      @scene.pbRefresh rescue nil
    end
    @scene.pbEndBuyScene
  end
end

if defined?(NetworkClient)
  NetworkClient.on("ghost_shop") { |d| GhostShop.offer(d) }
  NetworkClient.on("ghost_gift") { |d| GhostShop.gift(d) }
  NetworkClient.on("ghost_shop_ok") { |d| GhostShop.got(d) }
  NetworkClient.on("ghost_shop_no") { |d| GhostShop.got(d) }
end
EventHandlers.add(:on_frame_update, :ghost_shop, proc { GhostShop.tick })
