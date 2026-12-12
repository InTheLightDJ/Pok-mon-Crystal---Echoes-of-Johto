#===============================================================================
# The ghosts' daily errand (server: handlers/ghost_favors.js, ERRANDS)
#
# Once a day the Ghost Guy or Ghost Girl asks for some items "before
# midnight" (the server's midnight). Everyone who brings them gets a gift once
# (ghost_gift, 09 Ghost Trainer/004_GhostShop.rb hands it over).
# Handing them in: the pause menu's "Ghost Errand" (only while one is out).
#===============================================================================
module GhostErrand
  @errand = nil    # ghost_errand: { "who", "item", "name", "plural", "qty", "done", "ends" (uptime) }

  class << self
    attr_reader :errand

    def receive(d)
      unless d.is_a?(Hash) && d["active"]
        @errand = nil
        return
      end
      @errand = d.merge("ends" => System.uptime + d["ends_in"].to_i)
      if d["fresh"] && !d["done"]
        GhostFavors.instance_variable_get(:@notes) <<
          _INTL("{1}: Bring me {2} before midnight! (Pause menu: Ghost Errand)", GhostFavors.ghost_name(d["who"]), what)
      end
    end

    def active?
      @errand && System.uptime < @errand["ends"] && (NetworkAuth.logged_in? rescue false)
    end

    def item; @errand["item"].to_s.to_sym; end

    def item_name
      GameData::Item.exists?(item) ? (qty == 1 ? GameData::Item.get(item).name : GameData::Item.get(item).name_plural) : @errand["name"].to_s
    end

    def qty; @errand["qty"].to_i; end
    def what; _INTL("{1} {2}", qty, item_name); end

    def time_left
      s = [(@errand["ends"] - System.uptime).to_i, 0].max
      h = s / 3600
      m = (s % 3600) / 60
      h > 0 ? _INTL("{1}h {2}m", h, m) : _INTL("{1} min", m)
    end

    def show
      who = GhostFavors.ghost_name(@errand["who"])
      if @errand["done"]
        pbMessage(_INTL("{1}: You already brought me {2} today. Thank you! Come back tomorrow.", who, item_name))
        return
      end
      pbMessage(_INTL("{1} wants {2} before midnight.\n({3} left)", who, what, time_left))
      have = GameData::Item.exists?(item) ? $bag.quantity(item) : 0
      if have < qty
        pbMessage(_INTL("You have {1}. Find {2} more!", have, qty - have))
        return
      end
      return unless pbConfirmMessage(_INTL("Hand over {1}?", what))
      result = nil
      cb = NetworkClient.on("ghost_errand_result") { |d| result = d }
      NetworkClient.send_msg({ action: "ghost_errand_give", item: item.to_s, qty: qty })
      120.times do
        Graphics.update
        Input.update
        NetworkClient.update
        break if result
      end
      NetworkClient.remove("ghost_errand_result", cb)
      if result && result["ok"]
        $bag.remove(item, qty)
        @errand["done"] = true
        pbMessage(_INTL("You handed over {1}. They vanished into thin air!", what))
        (Game.save(safe: true) rescue nil)
      elsif result && result["reason"] == "done"
        @errand["done"] = true
        pbMessage(_INTL("{1}: You already brought me some today!", who))
      elsif result && result["reason"] == "over"
        @errand = nil
        pbMessage(_INTL("{1}: Too late! It's past midnight.", who))
      elsif result
        pbMessage(_INTL("{1}: That's not what I asked for...", who))
      else
        pbMessage(_INTL("Couldn't reach the server. Try again in a moment."))
      end
    end
  end
end

NetworkClient.on("ghost_errand") { |d| GhostErrand.receive(d) }

MenuHandlers.add(:pause_menu, :ghost_errand, {
  "name"      => _INTL("Ghost Errand"),
  "order"     => 56,
  "condition" => proc { next GhostErrand.active? },
  "desc"      => _INTL("What the ghosts want before midnight"),
  "effect"    => proc { |menu|
    pbPlayDecisionSE
    menu.pbHideMenu
    GhostErrand.show
    menu.pbRefresh
    menu.pbShowMenu
    next false
  }
})
