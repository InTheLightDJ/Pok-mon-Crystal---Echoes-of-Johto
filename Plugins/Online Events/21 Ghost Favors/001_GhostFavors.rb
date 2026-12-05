#===============================================================================
# The ghosts' favors and demands (server: handlers/ghost_favors.js)
#
# Favors: the Ghost Guy or Ghost Girl asks the whole server for one in chat; the
# first player to do it gets a gift (09 Ghost Trainer/004_GhostShop.rb hands
# it over: ghost_gift). This game's part:
#   - a trainer beaten (TrainerBattle.start won): the server hears which
#     (ghost_favor_trainer), for "<Trainer> on <Route> doesn't believe in ghosts"
#     and for a demand to beat one
#   - Professor Oak's request (Data/Scripts/023_Networking/013_NetworkProfessor.rb)
#     while the "trick Oak with a Ditto" favor is out: a Ditto in the party can
#     be passed off as what he wants (the server rolls whether he falls for it)
# Demands (be mean to a ghost): a text box says what they want and how long
# you've got (a timer in the corner); not done in time: Ghost Prison
# (002_GhostPrison.rb).
#===============================================================================
module GhostFavors
  @favor   = nil     # ghost_favor_state: { "kind", "who", "map_id", "trainer", ... }
  @demand  = nil     # { "who", "kind", "text", "ends" (uptime), "map_id", "trainer" }
  @notes   = []      # text boxes waiting for a free moment
  @hello   = false

  class << self
    attr_reader :favor, :demand

    def online?; defined?(NetworkAuth) && NetworkAuth.logged_in?; end
    def ghost_name(who); who.to_s == "girl" ? _INTL("Ghost Girl") : _INTL("Ghost Guy"); end
    def plain(text); defined?(GhostShop) ? GhostShop.plain(text) : text.to_s; end

    def free?
      $scene.is_a?(Scene_Map) && !$game_temp.player_transferring && !$game_temp.in_battle &&
        !$game_temp.message_window_showing && !$game_temp.in_menu &&
        !$game_system.map_interpreter.running? && !$game_player.move_route_forcing
    end

    def set_favor(d)
      @favor = (d.is_a?(Hash) && d["active"]) ? d : nil
    end

    def ditto_favor?; @favor && @favor["kind"] == "ditto"; end

    def set_demand(d)
      return unless d.is_a?(Hash)
      @demand = d.merge("ends" => System.uptime + d["seconds"].to_i)
      text = plain(d["text"])
      if text.empty?
        mins = (d["seconds"].to_i / 60.0).ceil
        text = _INTL("You still owe me, remember? {1} more minute(s)... or it's Ghost Prison.", mins)
      end
      @notes << _INTL("{1}: {2}", ghost_name(d["who"]), text)
    end

    def demand_done(d)
      @demand = nil
      @notes << _INTL("{1}: Hmph. Fine. We're square.", ghost_name(d && d["who"]))
    end

    # a trainer beaten: the server checks it against the favor / their demand
    def trainer_won(args)
      return unless online?
      return unless (@favor && @favor["kind"] == "doubter") || (@demand && @demand["kind"] == "trainer")
      name = nil
      args.each_with_index do |a, i|
        nxt = args[i + 1]
        if (a.is_a?(Symbol) || a.is_a?(String)) && nxt.is_a?(String)
          name = nxt
          break
        elsif a.respond_to?(:name) && a.respond_to?(:trainer_type)
          name = a.name
          break
        end
      end
      return unless name
      NetworkClient.send_msg({ action: "ghost_favor_trainer", map_id: $game_map.map_id, name: name.to_s })
    rescue StandardError => e
      echoln("[GhostFavors] trainer_won: #{e.message}") if $DEBUG
    end

    def tick
      now_online = online? && $player
      if now_online && !@hello
        NetworkClient.send_msg({ action: "ghost_favor_hello" })
      end
      @hello = now_online
      @demand = nil if @demand && System.uptime > @demand["ends"] + 30
      update_timer
      return if @notes.empty? || !free?
      pbMessage(@notes.shift)
    end

    #---------------------------------------------------------------------------
    # A demand's timer, top-right
    #---------------------------------------------------------------------------
    def update_timer
      show = @demand && $scene.is_a?(Scene_Map) && System.uptime < @demand["ends"]
      unless show
        @timer&.dispose
        @timer = nil
        return
      end
      left = (@demand["ends"] - System.uptime).ceil
      if !@timer || @timer.disposed?
        @timer = BitmapSprite.new(150, 24, nil)
        @timer.z = 99_999
        @timer.x = Graphics.width - 154
        @timer.y = 4
        pbSetSmallFont(@timer.bitmap)
        @timer_left = nil
      end
      return if @timer_left == left
      @timer_left = left
      b = @timer.bitmap
      b.clear
      b.fill_rect(0, 0, 150, 24, Color.new(20, 0, 30, 170))
      label = _INTL("Ghost demand {1}:{2}", left / 60, format("%02d", left % 60))
      pbDrawShadowText(b, 0, 4, 150, 20, label, Color.new(240, 200, 255), Color.new(40, 0, 50), 1)
    end
  end
end

NetworkClient.on("ghost_favor_state") { |d| GhostFavors.set_favor(d) }
NetworkClient.on("ghost_demand")      { |d| GhostFavors.set_demand(d) }
NetworkClient.on("ghost_demand_done") { |d| GhostFavors.demand_done(d) }
EventHandlers.add(:on_frame_update, :ghost_favors, proc { GhostFavors.tick })

#-------------------------------------------------------------------------------
# A trainer beaten
#-------------------------------------------------------------------------------
class TrainerBattle
  class << self
    alias _ghost_favors_start start unless method_defined?(:_ghost_favors_start)
    def start(*args)
      won = _ghost_favors_start(*args)
      GhostFavors.trainer_won(args) if won
      won
    end
  end
end

#-------------------------------------------------------------------------------
# Professor Oak and a Ditto (the "trick Oak" favor)
#-------------------------------------------------------------------------------
alias _ghost_favors_professorInteract professorInteract unless defined?(_ghost_favors_professorInteract)
def professorInteract(who)
  return _ghost_favors_professorInteract(who) unless who == "oak" && GhostFavors.ditto_favor? && NetworkAuth.logged_in?
  req = NetworkProfessor.oak_request
  return _ghost_favors_professorInteract(who) if req.nil? || req["claimed"]
  wanted = req["species"].to_s.to_sym
  return _ghost_favors_professorInteract(who) if $player.party.any? { |p| p.isSpecies?(wanted) }
  idx = $player.party.index { |p| !p.egg? && p.isSpecies?(:DITTO) }
  return _ghost_favors_professorInteract(who) unless idx
  name  = req["display_name"].to_s
  label = _INTL("{1} server token(s)", req["tokens"].to_i)
  pbMessage(_INTL("Ah, {1}! I'm researching {2} at the moment.\nIf you bring me one from your party I'll reward you with {3}!", $player.name, name, label))
  pbMessage(_INTL("(The ghosts' prank... your Ditto could pretend to be a {1}.)", name))
  return unless pbConfirmMessage(_INTL("Have your Ditto transform into {1} and hand it over?", name))
  ditto = $player.party[idx]
  pbSEPlay("Battle damage weak") rescue nil
  pbMessage(_INTL("{1} transformed into {2}! ...mostly.", ditto.name, name))
  result = nil
  cb = NetworkClient.on("professor_claim_result") { |d| result = d if d["who"] == "oak" }
  NetworkClient.send_msg({ action: "professor_claim", who: "oak", species: req["species"], ditto: true })
  90.times do
    Graphics.update
    NetworkClient.update
    break if result
  end
  NetworkClient.remove("professor_claim_result", cb)
  if result && result["ok"]
    $player.party.delete_at(idx)
    pbMessage(_INTL("Wonderful! This {1} will be invaluable to my research!\nHere are {2} server token(s) as promised!", name, result["tokens"].to_i))
    pbMessage(_INTL("...Professor Oak didn't notice a thing. Somewhere, a ghost is giggling."))
  elsif result && result["reason"] == "ditto_spotted"
    pbMessage(_INTL("Hm? Wait a moment... this {1} is rather... squishy.", name))
    pbMessage(_INTL("Ho ho! This is a DITTO! Nice try, {1}. I've been doing this a long time!", $player.name))
    pbMessage(_INTL("{1} turned back into itself, looking embarrassed.", ditto.name))
  elsif result && result["reason"] == "already_claimed"
    pbMessage(_INTL("Oh! It seems someone just beat you to it - sorry!\nCome back for my next request!"))
  elsif result
    pbMessage(_INTL("Professor Oak squints at your {1}. You lose your nerve and put it away.", name))
  else
    pbMessage(_INTL("I couldn't reach the server. Please try again in a moment."))
  end
end
