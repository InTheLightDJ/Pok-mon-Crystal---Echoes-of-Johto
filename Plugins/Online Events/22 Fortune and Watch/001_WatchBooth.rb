#===============================================================================
# The watch booth (server: handlers/watch_booth.js)
#
# An NPC event with a Script command:  pbWatchBooth
#   (or pbWatchBooth("Madame Vera") for a name in the messages)
# Put it LAST in the event (the watch starts as the event ends).
#
# For 2 server tokens (Stardust first) the camera follows the Ghost Guy, the
# Ghost Girl, or Minigame Jack (only for players with the Keep Silent ribbon)
# for up to 15 minutes, the same way the admins' GhostWatch / GirlWatch /
# JackWatch do: the player is hidden and can't move; Back stops it early, and
# either way they're put back where they were.
#===============================================================================
module FortuneNet
  WAIT = 300          # frames to wait for the server (5 s)
  @replies = {}

  class << self
    def got(d)
      @replies[d["req"].to_s] = d if d.is_a?(Hash) && d["req"]
    end

    # send action (+ extra) and wait for the answer: the reply hash, or nil
    def ask(action, extra = {})
      return nil unless (NetworkClient.connected? rescue false)
      req = "#{Time.now.to_i.to_s(36)}#{rand(36**5).to_s(36)}"
      NetworkClient.send_msg({ action: action, req: req }.merge(extra))
      WAIT.times do
        Graphics.update
        Input.update
        NetworkClient.update
        return @replies.delete(req) if @replies.key?(req)
      end
      nil
    rescue StandardError => e
      echoln("[FortuneNet] #{e.message}") if $DEBUG
      nil
    end
  end
end

%w[watch_menu watch_ok watch_no fortune_ok fortune_no].each { |ev| NetworkClient.on(ev) { |d| FortuneNet.got(d) } }

module WatchBooth
  @who    = nil      # :guy / :girl / :jack while a paid watch is going
  @until  = 0
  @began  = 0
  @done_msg = false

  class << self
    def watcher(who)
      case who
      when :guy  then GhostTrainer
      when :girl then GhostGirl
      end
    end

    def watching?(who)
      who == :jack ? MinigameJackWatch.watching? : watcher(who).watching?
    end

    def start(who, ms)
      @who   = who
      @began = System.unscaled_uptime
      @until = @began + ms / 1000.0
      watcher(who).start_watch unless who == :jack   # (Jack's: the server sends jack_watch)
    end

    def stop
      who = @who
      @who = nil
      return unless who
      if who == :jack
        MinigameJackWatch.stop if MinigameJackWatch.watching?
      else
        w = watcher(who)
        w.stop_watch if w.watching? && !w.carried?
      end
      @done_msg = true
    end

    def tick
      if @who
        # stopped early (Back) or never got going: done
        return @who = nil if !watching?(@who) && System.unscaled_uptime - @began > 10
        stop if System.unscaled_uptime >= @until
      end
      return unless @done_msg
      return if !$scene.is_a?(Scene_Map) || $game_temp.player_transferring || $game_temp.message_window_showing ||
                pbMapInterpreterRunning? || $game_temp.in_menu
      @done_msg = false
      pbMessage(_INTL("...and the vision fades. Your time's up!"))
    end
  end
end

EventHandlers.add(:on_frame_update, :watch_booth, proc { WatchBooth.tick })

def pbWatchBooth(name = nil)
  me = name ? "#{name}: " : ""
  unless (NetworkClient.connected? rescue false) && (NetworkAuth.logged_in? rescue false)
    pbMessage(_INTL("{1}My crystal needs the server to see anything. Come back when you're online.", me))
    return false
  end
  if WatchBooth.instance_variable_get(:@who)
    pbMessage(_INTL("{1}You're already watching someone!", me))
    return false
  end
  pbMessage(_INTL("{1}Welcome! For a few tokens, my crystal lets you watch the spirits wander Johto...", me))
  menu = FortuneNet.ask("watch_menu")
  unless menu
    pbMessage(_INTL("{1}The crystal is cloudy... try again in a moment.", me))
    return false
  end
  cost = menu["cost"].to_i
  mins = menu["mins"].to_i
  choices = []
  choices << [:guy,  _INTL("Ghost Guy")]  if menu["guy"]  && GhostTrainer.instance_variable_get(:@state)
  choices << [:girl, _INTL("Ghost Girl")] if menu["girl"] && GhostGirl.instance_variable_get(:@state)
  choices << [:jack, _INTL("Jack")]       if menu["jack"]
  if choices.empty?
    pbMessage(_INTL("{1}Hmm... nobody's out wandering right now. Come back later!", me))
    return false
  end
  pbMessage(_INTL("{1}Psst... I know your secret. And you know his. I can show you Jack, too.", me)) if menu["jack"]
  pick = pbMessage(_INTL("{1}Who would you like to watch? ({2} tokens, up to {3} minutes)", me, cost, mins),
                   choices.map { |c| c[1] } + [_INTL("Cancel")], choices.length + 1)
  return false if pick < 0 || pick >= choices.length
  who = choices[pick][0]
  unless pbConfirmMessage(_INTL("{1}{2} tokens to watch {3}. Press Back any time to stop. Okay?", me, cost, choices[pick][1]))
    pbMessage(_INTL("{1}Another time, then.", me))
    return false
  end
  r = FortuneNet.ask("watch_buy", { who: who.to_s })
  if !r
    pbMessage(_INTL("{1}The crystal flickered... nothing happened. Try again in a moment.", me))
    return false
  elsif r["event"] == "watch_no"
    pbMessage(_INTL("{1}{2}", me, r["reason"].to_s))
    return false
  end
  pbMessage(_INTL("{1}Gaze into the crystal...", me))
  WatchBooth.start(who, r["ms"].to_i)
  true
end
