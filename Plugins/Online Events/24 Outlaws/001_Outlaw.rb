#===============================================================================
# Outlaws (server: ServerStuff/handlers/outlaw.js)
#
# Options > Steal (Off / On). On:
#   - a ball thrown at another trainer's follower (theirs on too) tries to
#     steal it, with the ball's normal catch odds (002_Throws.rb)
#   - your own follower can be stolen the same way
#   - your follower has to stay out (the follower key won't put it away)
#   - your name shows red to everyone else
#   - crimes earn a bounty, and bounty hunters come for you (003_Hunters.rb)
# A stolen Pokémon stays with the server for an hour, and the thief has to
# stay online (log off and it runs home). Its trainer gets it back by tagging
# the thief (standing next to them); if they don't, it's the thief's. Caught
# by a bounty hunter: jail (004_Jail.rb), the bounty wiped, and any stolen
# Pokémon still held goes home.
# A bounty shows after an outlaw's name. Anyone can walk up to them and press
# the action button to claim it: a PvP battle they can't turn down. Win it and
# they go to jail, and you get 10% of their bounty.
# Steal can't be turned off with a bounty on you, while you're holding a
# stolen Pokémon, in jail, or in the first 10 minutes after turning it on.
#===============================================================================
class PokemonSystem
  attr_writer :steal_mode
  def steal_mode; @steal_mode ||= 0; end   # 0 = off, 1 = on
end

class PokemonGlobalMetadata
  attr_writer :outlaw_received             # delivery ids already taken in (never twice)
  def outlaw_received; @outlaw_received ||= []; end
end

module Outlaw
  TIER_NAMES = { 1 => "Officer Jenny", 2 => "Cynthia & Lance", 3 => "Red & Wes" }

  @state      = nil      # the server's outlaw_state
  @state_at   = 0        # when it came (System.uptime)
  @hello      = false
  @notes      = []       # messages waiting for the map
  @deliveries = []       # outlaw_deliver packets waiting to be taken in
  @locked     = {}       # steal token => the Pokémon the server asked about
  @last_hud   = nil

  class << self
    attr_reader :state

    def online?; defined?(NetworkAuth) && NetworkAuth.logged_in? && $player; end
    def steal_on?; $PokemonSystem && $PokemonSystem.steal_mode == 1; end
    def bounty; (@state && @state["bounty"]).to_i; end
    def tier; online? && steal_on? ? (@state && @state["tier"]).to_i : 0; end
    def heists; (@state && @state["heists"]) || []; end
    def hot?; heists.any? { |h| h["role"] == "thief" }; end

    # only one Pokémon (eggs don't count): nobody could steal from you, so you
    # can't play Steal. (A Pokémon is never taken from someone with fewer than
    # 2 able to battle, so with that, your throws can't steal either.)
    def solo?; $player.nil? || $player.party.count { |p| !p.egg? } < 2; end
    def robbable?; $player && $player.able_pokemon_count >= 2; end

    def free?
      $scene.is_a?(Scene_Map) && !$game_temp.player_transferring && !$game_temp.in_battle &&
        !$game_temp.message_window_showing && !$game_temp.in_menu &&
        !$game_system.map_interpreter.running? && !$game_player.move_route_forcing
    end

    def note(text); @notes << text if text && !text.empty?; end

    #---------------------------------------------------------------------------
    # The option
    #---------------------------------------------------------------------------
    def set_steal(on)
      return if on == steal_on?
      if on
        if solo?
          note(_INTL("You need at least 2 Pokémon in your party to turn Steal on. It's only fair: someone has to be able to steal from you too!"))
          return
        end
        $PokemonSystem.steal_mode = 1
        NetworkClient.send_msg({ action: "outlaw_steal_set", on: true }) if online?
        force_follower
        note(_INTL("Steal is on! Throw a ball at another red-named trainer's Pokémon to steal it. Watch out, yours can be stolen too!"))
        return
      end
      reason = @state && @state["lock"]
      if reason
        note(lock_text(reason, 0))
        return
      end
      $PokemonSystem.steal_mode = 0
      NetworkClient.send_msg({ action: "outlaw_steal_set", on: false }) if online?
    end

    def lock_text(reason, mins)
      case reason.to_s
      when "bounty" then _INTL("You can't turn Steal off with a bounty on your head. Pay your fine or do your time first.")
      when "hot"    then _INTL("You can't turn Steal off while you're holding a stolen Pokémon!")
      when "jail"   then _INTL("You can't turn Steal off in jail.")
      when "fresh"
        mins.to_i > 0 ? _INTL("Steal has to stay on for {1} more min.", mins) : _INTL("Steal has to stay on a little longer.")
      else _INTL("Steal can't be turned off right now.")
      end
    end

    def force_follower
      return unless defined?(FollowingPkmn) && FollowingPkmn.can_check?
      FollowingPkmn.toggle_on if !$PokemonGlobal.follower_toggled && FollowingPkmn.get_pokemon
    rescue StandardError => e
      echoln("[Outlaw] follower: #{e.message}") if $DEBUG
    end

    #---------------------------------------------------------------------------
    # From the server
    #---------------------------------------------------------------------------
    def got_state(d)
      @state = d
      @state_at = System.uptime
      $PokemonSystem.steal_mode = d["steal"] ? 1 : 0 if d.key?("steal")
      @last_hud = nil
    end

    # how long a heist has left (ms), counting down here while its clock runs
    def left_ms(h)
      left = h["left_ms"].to_i
      left -= ((System.uptime - @state_at) * 1000).to_i if h["running"]
      [left, 0].max
    end

    def steal_result(d)
      $PokemonSystem.steal_mode = d["on"] ? 1 : 0
      note(lock_text(d["reason"], d["mins"])) unless d["ok"]
    end

    def tier_up(d)
      case d["tier"].to_i
      when 1 then note(_INTL("There's a ${1} bounty on your head! Officer Jenny is watching the towns. Stay out of her sight!", d["bounty"].to_s_formatted))
      when 2 then note(_INTL("Your bounty hit ${1}! The Champions Cynthia and Lance are hunting you now. They see far, and they're fast!", d["bounty"].to_s_formatted))
      when 3 then note(_INTL("${1}! Legends are on your trail: Red and Wes are hunting you!", d["bounty"].to_s_formatted))
      end
    end

    # the victim's game: what's following us right now (not handed over yet)
    def steal_lock(d)
      token = d["token"].to_s
      pkmn = (FollowingPkmn.get_pokemon rescue nil)
      reason = nil
      reason = "off" unless steal_on?
      reason ||= "gone" unless pkmn && !pkmn.egg? && $PokemonGlobal.follower_toggled
      reason ||= "ball" unless OutlawThrow.ball_fits?(pkmn, d["ball"])
      reason ||= "last" if $player.able_pokemon_count < 2
      reason ||= "busy" if $game_temp.in_battle
      reason ||= "jail" if defined?(OutlawJail) && OutlawJail.active?
      if reason
        NetworkClient.send_msg({ action: "steal_lock_reply", token: token, ok: false, reason: reason })
        return
      end
      @locked[token] = pkmn
      NetworkClient.send_msg({ action: "steal_lock_reply", token: token, ok: true,
                               pokemon: NetworkTrade.serialize_pokemon(pkmn) })
    end

    # the victim's game: it was caught, hand it over
    def steal_take(d)
      token = d["token"].to_s
      pkmn = @locked.delete(token)
      idx = pkmn ? $player.party.index { |p| p.equal?(pkmn) } : nil
      reason = nil
      reason = "gone" unless idx
      reason ||= "last" if $player.able_pokemon_count < 2
      reason ||= "busy" if $game_temp.in_battle || $game_temp.in_menu
      if reason
        NetworkClient.send_msg({ action: "steal_taken", token: token, ok: false, reason: reason })
        return
      end
      $player.party.delete_at(idx)
      data = NetworkTrade.serialize_pokemon(pkmn)
      NetworkClient.send_msg({ action: "steal_taken", token: token, ok: true, pokemon: data, name: pkmn.name })
      (FollowingPkmn.refresh(false) rescue nil)
      (Game.save(safe: true) rescue nil)
    end

    def steal_notice(d)
      thief = d["thief"].to_s
      if d["kind"] == "tried"
        note(_INTL("{1} just tried to steal your Pokémon! It broke free.", thief))
      else
        note(_INTL("{1} stole your {2}!", thief, d["name"] || d["species"]))
        map = d["thief_map"] ? (pbGetMapNameFromId(d["thief_map"].to_i) rescue nil) : nil
        note(_INTL("Tag them (walk right up next to them) within 60 minutes to get it back!") +
             (map ? "\n" + _INTL("They were last seen in {1}.", map) : ""))
      end
    end

    def heist_end(d)
      other = d["other"].to_s
      name = d["name"] || d["species"]
      thief = d["role"] == "thief"
      case d["how"]
      when "tagged"  then note(thief ? _INTL("{1} tagged you! {2} went back to them.", other, name) : _INTL("You tagged {1}! {2} is coming home!", other, name))
      when "escaped" then note(thief ? _INTL("You got away with {1}! It's yours now.", name) : _INTL("{1} got away with your {2}...", other, name))
      when "busted"  then note(thief ? _INTL("{1} was taken off you and sent back to {2}.", name, other) : _INTL("{1} was arrested! {2} is coming home!", other, name))
      when "expired" then note(_INTL("{1} went back home to {2}.", name, thief ? other : $player.name))
      when "fled"    then note(thief ? _INTL("You logged off while holding {1}, so it ran back to {2}! (Fled the scene)", name, other) : _INTL("{1} logged off and ran! {2} is coming home!", other, name))
      end
    end

    # we brought an outlaw in (a bounty claim): our cut of their bounty
    def reward(d)
      amount = d["amount"].to_i
      return if amount <= 0
      $player.money += amount
      note(_INTL("You brought in {1}! You collected ${2} of their ${3} bounty.",
                 d["outlaw"], amount.to_s_formatted, d["bounty"].to_i.to_s_formatted))
      (Game.save(safe: true) rescue nil)
    end

    #---------------------------------------------------------------------------
    # Claiming a bounty: face an outlaw with a bounty and press the action button
    #---------------------------------------------------------------------------
    def check_claim
      return unless Input.trigger?(Input::USE)
      return if defined?(OutlawJail) && OutlawJail.active?
      _map, x, y = pbFacingTile($game_player.direction, $game_player)
      return if $game_map.events.values.any? { |e| e.x == x && e.y == y && !e.instance_variable_get(:@erased) }
      pt = OutlawThrow.peer_at(x, y)
      return unless pt && pt.kind == :player
      amount = OutlawThrow.peer_bounty(pt.username)
      return if amount <= 0
      claim(pt.username, amount)
    end

    def claim(name, amount)
      unless pbConfirmMessage(_INTL("{1} has a ${2} bounty on their head. Challenge them to bring them in?",
                                    name, amount.to_s_formatted))
        return
      end
      if $player.able_pokemon_count == 0
        pbMessage(_INTL("You don't have any Pokémon that can fight!"))
        return
      end
      NetworkBattle.bounty_claim = true
      NetworkBattle.request_battle(name, "single")
    ensure
      NetworkBattle.bounty_claim = false if defined?(NetworkBattle) && NetworkBattle.respond_to?(:bounty_claim=)
    end

    def heist_track(d)
      heists.each { |h| h["other_map"] = d["map_id"] if h["id"] == d["id"] }
      @last_hud = nil
    end

    #---------------------------------------------------------------------------
    # A Pokémon coming to us (stolen fair and square, or back home)
    #---------------------------------------------------------------------------
    def queue_delivery(d)
      @deliveries << d unless @deliveries.any? { |x| x["id"] == d["id"] }
    end

    def take_deliveries
      while (d = @deliveries.first)
        id = d["id"].to_s
        if $PokemonGlobal.outlaw_received.include?(id)
          @deliveries.shift
          NetworkClient.send_msg({ action: "outlaw_deliver_ack", id: id })
          next
        end
        pkmn = (NetworkTrade.deserialize_pokemon(d["pokemon"]) rescue nil)
        unless pkmn
          @deliveries.shift
          NetworkClient.send_msg({ action: "outlaw_deliver_ack", id: id })
          next
        end
        if $player.party_full? && $PokemonStorage.full?
          @deliveries.shift
          pbMessage(_INTL("{1} can't come to you: your party and PC are full! Make some room.", pkmn.name))
          return
        end
        @deliveries.shift
        pkmn.heal
        if d["kind"] == "stolen"
          pbMEPlay(pbGetWildCaptureME) rescue nil
          pbMessage(_INTL("You got away with it! {1} is yours now!", pkmn.name))
        else
          pbMEPlay("Pkmn get") rescue nil
          pbMessage(_INTL("{1} came back to you!", pkmn.name))
        end
        if $player.party_full?
          box = $PokemonStorage.pbStoreCaught(pkmn)
          pbMessage(_INTL("{1} was sent to Box \"{2}\".", pkmn.name, $PokemonStorage[box].name)) if box >= 0
        else
          $player.party.push(pkmn)
        end
        $player.pokedex.register(pkmn) rescue nil
        $player.pokedex.set_owned(pkmn.species) rescue nil
        $PokemonGlobal.outlaw_received << id
        $PokemonGlobal.outlaw_received.shift while $PokemonGlobal.outlaw_received.length > 50
        (Game.save(safe: true) rescue nil)
        NetworkClient.send_msg({ action: "outlaw_deliver_ack", id: id })
      end
    end

    #---------------------------------------------------------------------------
    # Every frame
    #---------------------------------------------------------------------------
    def tick
      now_online = online?
      if now_online && !@hello
        NetworkClient.send_msg({ action: "outlaw_hello", steal: steal_on?,
                                 jailed: defined?(OutlawJail) && OutlawJail.active? })
        force_follower if steal_on?
      end
      @hello = now_online ? true : false
      if free?
        unless @notes.empty?
          text = @notes.shift
          pbMessage(text)
          return
        end
        take_deliveries unless @deliveries.empty?
        check_claim if now_online
        check_solo if now_online
      end
      update_hud
    end

    # down to one Pokémon: Steal goes off (once; unless the server has it
    # locked on, and then throws can't steal till you've 2 again)
    def check_solo
      unless steal_on? && solo?
        @solo_off = false
        return
      end
      return if @solo_off || (@state && @state["lock"])
      @solo_off = true
      $PokemonSystem.steal_mode = 0
      NetworkClient.send_msg({ action: "outlaw_steal_set", on: false })
      note(_INTL("You only have one Pokémon in your party, so Steal was turned off. Nobody could steal from you, so you can't steal either!"))
    end

    #---------------------------------------------------------------------------
    # Top right: your bounty and the stolen-Pokémon clocks
    #---------------------------------------------------------------------------
    def hud_lines
      lines = []
      return lines unless online?
      heists.each do |h|
        left = left_ms(h) / 1000
        clock = format("%d:%02d", left / 60, left % 60)
        clock += " " + _INTL("(offline!)") unless h["running"]
        if h["role"] == "thief"
          lines << [_INTL("HOT {1} {2}", h["name"], clock), Color.new(255, 150, 60)]
        else
          where = h["other_map"] ? (pbGetMapNameFromId(h["other_map"].to_i) rescue nil) : nil
          lines << [_INTL("Tag {1}! {2}", h["other"], clock), Color.new(120, 220, 255)]
          lines << [where ? "  " + where : "  " + _INTL("(somewhere)"), Color.new(200, 230, 255)]
        end
      end
      if steal_on? && bounty > 0
        stars = "*" * tier
        lines << [_INTL("WANTED ${1} {2}", bounty.to_s_formatted, stars), Color.new(255, 90, 90)]
      end
      lines
    end

    def update_hud
      show = $scene.is_a?(Scene_Map) && !$game_temp.in_menu
      lines = show ? hud_lines : []
      if lines.empty?
        @hud&.dispose
        @hud = nil
        @last_hud = nil
        return
      end
      key = lines.map(&:first).join("|")
      return if key == @last_hud && @hud && !@hud.disposed?
      @last_hud = key
      w = 180
      h = 6 + (lines.length * 18)
      if !@hud || @hud.disposed? || @hud.bitmap.height != h
        @hud&.dispose
        @hud = BitmapSprite.new(w, h, nil)
        @hud.z = 99_997
        pbSetSmallFont(@hud.bitmap)
      end
      @hud.x = Graphics.width - w - 4
      @hud.y = 4
      b = @hud.bitmap
      b.clear
      b.fill_rect(0, 0, w, h, Color.new(20, 10, 10, 170))
      lines.each_with_index do |(text, color), i|
        pbDrawShadowText(b, 6, 3 + (i * 18), w - 12, 18, text, color, Color.new(20, 20, 20))
      end
    end

    #---------------------------------------------------------------------------
    # Pause menu: Wanted
    #---------------------------------------------------------------------------
    def menu?; online? && (steal_on? || bounty > 0 || heists.any?); end

    def ask(msg, event, frames = 200)
      result = nil
      cb = NetworkClient.on(event) { |d| result = d }
      NetworkClient.send_msg(msg)
      frames.times { Graphics.update; Input.update; NetworkClient.update; break if result }
      NetworkClient.remove(event, cb)
      result
    end

    def show_menu
      loop do
        b = bounty
        info = if b > 0
                 _INTL("Bounty: ${1}\nHunted by: {2}", b.to_s_formatted, TIER_NAMES[tier] || _INTL("nobody yet"))
               else
                 _INTL("Bounty: none. Your record is clean... for now.")
               end
        crimes = ((@state && @state["crimes"]) || []).last(3).map { |c| "#{c['label']} (+$#{c['amount']})" }
        info += "\n" + crimes.join(", ") unless crimes.empty?
        cmds = [_INTL("Most Wanted")]
        cmds << _INTL("Pay Fine (${1})", (b * 2).to_s_formatted) if b > 0
        cmds << _INTL("Cancel")
        choice = pbMessage(info, cmds, cmds.length)
        case cmds[choice]
        when _INTL("Most Wanted") then show_board
        when _INTL("Cancel"), nil then break
        else
          pay_fine(b * 2)
        end
      end
    end

    def show_board
      d = ask({ action: "outlaw_board" }, "outlaw_board")
      rows = d ? (d["rows"] || []) : nil
      if rows.nil?
        pbMessage(_INTL("Couldn't reach the server."))
      elsif rows.empty?
        pbMessage(_INTL("MOST WANTED\nNobody! The streets are safe... for now."))
      else
        text = rows.first(5).each_with_index.map do |r, i|
          "#{i + 1}. #{r['name']} $#{r['bounty'].to_i.to_s_formatted}#{r['online'] ? '' : ' (away)'}"
        end
        pbMessage(_INTL("MOST WANTED") + "\n" + text.first(3).join("\n"))
        pbMessage(text[3..].join("\n")) if text.length > 3
        pbMessage(_INTL("Walk up to a wanted trainer and press the action button to bring them in. You get 10% of their bounty!"))
      end
    end

    def pay_fine(fine)
      if hot?
        pbMessage(_INTL("You can't pay a fine while you're holding a stolen Pokémon!"))
        return
      end
      if $player.money < fine
        pbMessage(_INTL("The fine is ${1}. You don't have enough money!", fine.to_s_formatted))
        return
      end
      return unless pbConfirmMessage(_INTL("Pay ${1} to clear your bounty?", fine.to_s_formatted))
      d = ask({ action: "outlaw_pay", fine: fine }, "outlaw_pay_result")
      if d && d["ok"]
        $player.money -= fine
        pbSEPlay("Mart buy item") rescue nil
        pbMessage(_INTL("You paid ${1}. Your record is clean!", fine.to_s_formatted))
        (Game.save(safe: true) rescue nil)
      elsif d && d["reason"] == "changed"
        pbMessage(_INTL("Your bounty changed. Check it again."))
      else
        pbMessage(_INTL("Couldn't pay the fine right now."))
      end
    end
  end
end

#===============================================================================
# The option
#===============================================================================
MenuHandlers.add(:options_menu, :steal_mode, {
  "name"        => _INTL("Steal"),
  "order"       => 77,
  "type"        => EnumOption,
  "parameters"  => [_INTL("Off"), _INTL("On")],
  "description" => _INTL("On: steal followers from other Steal players with a thrown ball, and risk yours. Crimes earn bounties!"),
  "get_proc"    => proc { next $PokemonSystem.steal_mode },
  "set_proc"    => proc { |value, _scene| Outlaw.set_steal(value == 1) }
})

MenuHandlers.add(:pause_menu, :outlaw_wanted, {
  "name"      => _INTL("Wanted"),
  "order"     => 56,
  "condition" => proc { next Outlaw.menu? },
  "desc"      => _INTL("Your bounty, the Most Wanted, and paying your fine"),
  "effect"    => proc { |_menu|
    pbPlayDecisionSE
    Outlaw.show_menu
    next false
  }
})

# with Steal on, the follower key won't put your Pokémon away
module FollowingPkmn
  class << self
    alias _outlaw_toggle toggle unless method_defined?(:_outlaw_toggle)

    def toggle(forced = nil, anim = nil)
      if forced.nil? && Outlaw.steal_on? && $PokemonGlobal.follower_toggled
        pbMessage(_INTL("With Steal on, your Pokémon has to follow you!"))
        return
      end
      _outlaw_toggle(forced, anim)
    end
  end
end

NetworkClient.on("outlaw_state")        { |d| Outlaw.got_state(d) }
NetworkClient.on("outlaw_steal_result") { |d| Outlaw.steal_result(d) }
NetworkClient.on("outlaw_tier")         { |d| Outlaw.tier_up(d) }
NetworkClient.on("steal_lock")          { |d| Outlaw.steal_lock(d) }
NetworkClient.on("steal_take")          { |d| Outlaw.steal_take(d) }
NetworkClient.on("steal_notice")        { |d| Outlaw.steal_notice(d) }
NetworkClient.on("heist_end")           { |d| Outlaw.heist_end(d) }
NetworkClient.on("heist_track")         { |d| Outlaw.heist_track(d) }
NetworkClient.on("outlaw_deliver")      { |d| Outlaw.queue_delivery(d) }
NetworkClient.on("outlaw_reward")       { |d| Outlaw.reward(d) }

EventHandlers.add(:on_frame_update, :outlaw, proc { Outlaw.tick })
