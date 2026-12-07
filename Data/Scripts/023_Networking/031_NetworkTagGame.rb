#===============================================================================
# NetworkTagGame — real-time multiplayer Tag minigame.
#
# NPC script (Ruby):  NetworkTagGame.show_npc_dialogue
#
# All game logic (roster, roles, timers, tag detection, scoring, prizes) is
# server-authoritative — see ServerStuff/handlers/tag.js. This file just:
#   - lets the player sign up via the NPC, and ready up (talk to the NPC again
#     while signed up: when everyone's ready the game starts early),
#   - reacts to server-pushed role changes (shows a small on-screen HUD with
#     the clock, your role and who's It, and force-freezes the player for 3
#     seconds when they get tagged),
#   - lets everyone run during a round (running shoes or not),
#   - shows the final result when the game ends.
#
# Map transfers (to the game map and to spawn points) reuse the existing
# generic 'teleport' event already handled by NetworkOverworld.tick — no new
# transfer code needed here.
#===============================================================================

module NetworkTagGame
  @active          = false
  @my_role         = nil
  @my_score        = 0
  @its             = []
  @game_start_time = nil
  @game_seconds    = 600
  @timer_display   = nil
  @role_display    = nil

  def self.active?
    @active
  end

  #=============================================================================
  # NPC entry point
  #=============================================================================
  def self.show_npc_dialogue
    unless NetworkAuth.logged_in?
      pbMessage(_INTL("You need to be online to join a game of Tag."))
      return
    end

    if @active
      pbMessage(_INTL("\"You're in the middle of a round! Go, go, go!\""))
      return
    end

    return unless pbConfirmMessage(_INTL("\"Wanna play some Tag? We need at least 3 players, and a round runs for 10 minutes!\""))

    result = _ask({ action: 'tag_signup' }, 'tag_signup_result')
    unless result.is_a?(Hash)
      pbMessage(_INTL("No response from the server. Try again in a moment."))
      return
    end
    pbMessage(result['message'] || (result['ok'] ? _INTL("You're signed up!") : _INTL("Couldn't sign you up.")))

    # already signed up: ready up to start sooner
    return unless result['can_ready']
    return unless pbConfirmMessage(_INTL("\"Ready to start now? When everyone who signed up is ready, we start right away!\" ({1}/{2} ready)",
                                         result['ready'].to_i, result['humans'].to_i))
    ready = _ask({ action: 'tag_ready' }, 'tag_ready_result')
    pbMessage(ready.is_a?(Hash) ? ready['message'].to_s : _INTL("No response from the server. Try again in a moment."))
  end

  # send a message and wait (up to ~5 s) for one answer event
  def self._ask(msg, event)
    result = nil
    NetworkClient.on(event) { |d| result = d }
    NetworkClient.send_msg(msg)
    300.times { Graphics.update; Input.update; NetworkClient.update; break if result }
    NetworkClient.off(event)
    result
  end

  #=============================================================================
  # HUD
  #=============================================================================
  def self._role_label(role, score)
    line = role == 'it' ? _INTL("IT! ({1} pts)", score) : _INTL("RUN! ({1} pts)", score)
    others = (@its || []).reject { |n| n.to_s.downcase == NetworkAuth.username.to_s.downcase }
    return line if others.empty?
    names = others.first(2).map { |n| n.to_s.length > 8 ? "#{n.to_s[0, 7]}." : n.to_s }.join(" & ")
    "#{line}\n" + (role == 'it' ? _INTL("Also It: {1}", names) : _INTL("It: {1}", names))
  end

  def self._update_role_text(text)
    return unless @role_display && !@role_display.disposed?
    @role_display.text = text
  end

  # the round's clock: seconds left, counted on the same clock TimerDisplay
  # reads (System.unscaled_uptime; mixing in the speed-up clock made it show
  # 45 minutes)
  def self._start(game_seconds)
    @active          = true
    @game_start_time = System.unscaled_uptime
    @game_seconds    = game_seconds.to_i
    if @timer_display && !@timer_display.disposed?
      @timer_display.start_time = @game_start_time
      @timer_display.instance_variable_set(:@max_time, @game_seconds)
    end
  end

  def self._stop
    @active   = false
    @my_role  = nil
    @my_score = 0
    @its      = []
    @timer_display&.dispose unless @timer_display&.disposed?
    @role_display&.dispose  unless @role_display&.disposed?
    @timer_display = nil
    @role_display  = nil
  end

  # A small always-on-screen label showing the player's current Tag role,
  # score and who's It. Mirrors TimerDisplay's Window_AdvancedTextPokemon
  # approach (see 018_Alternate battle modes/002_BugContest.rb).
  class RoleDisplay
    def initialize(text)
      @win = Window_AdvancedTextPokemon.newWithSize("", 0, 0, 150, 64)
      @win.z = 99999
      self.text = text
    end

    def text=(str)
      lines = str.to_s.split("\n")
      @win.height = lines.length > 1 ? 96 : 64
      @win.text = lines.map { |l| "<ac>#{l}</ac>" }.join("\n")
    end

    def update; end

    def dispose
      @win.dispose
    end

    def disposed?
      @win.disposed?
    end
  end

  # Recreate the HUD (timer + role label) whenever the spriteset changes,
  # exactly like the Lake Fishing Contest's countdown timer.
  EventHandlers.add(:on_map_or_spriteset_change, :show_tag_hud,
    proc { |scene, _map_changed|
      next unless NetworkTagGame.active?
      @timer_display = TimerDisplay.new(@game_start_time, @game_seconds)
      @role_display  = RoleDisplay.new(NetworkTagGame._role_label(@my_role || 'not_it', @my_score))
      scene.spriteset.addUserSprite(@timer_display)
      scene.spriteset.addUserSprite(@role_display)
    }
  )

  # ── Server → client ────────────────────────────────────────────────────────
  NetworkClient.on('tag_role_update') do |d|
    role  = d['role']
    score = d['score'].to_i
    NetworkTagGame._start(d['game_seconds']) if d['game_seconds']
    @my_role  = role
    @my_score = score
    NetworkTagGame._update_role_text(NetworkTagGame._role_label(role, score))

    if d['was_tagged']
      # The Wait move command's parameter is in 1/20-second units, not real
      # frames (Game_Character#move_type_custom does `parameters[0] / 20.0`
      # and compares that against real elapsed seconds) — using
      # Graphics.frame_rate here would both mistime the freeze and, worse,
      # a default RPG::MoveRoute has repeat=true, which was the real cause
      # of the freeze never ending (it just looped the Wait forever).
      wait_units = ((d['frozen_seconds'] || 3).to_f * 20).round
      route = RPG::MoveRoute.new
      route.repeat = false
      route.list.push(RPG::MoveCommand.new(PBMoveRoute::WAIT, [wait_units]))
      route.list.push(RPG::MoveCommand.new(0))
      $game_player&.force_move_route(route)
    end
  end

  # who's It now (sent to everyone in the round whenever it changes), and the
  # seconds left to keep the clock honest
  NetworkClient.on('tag_its') do |d|
    @its = Array(d['its']).map(&:to_s)
    NetworkTagGame._start(d['game_seconds']) if @active && d['game_seconds']
    NetworkTagGame._update_role_text(NetworkTagGame._role_label(@my_role || 'not_it', @my_score))
  end

  # "Apin is ready to start Tag!" (while signups are open)
  NetworkClient.on('tag_notice') do |d|
    pbMessage(d['message'].to_s) unless d['message'].to_s.empty?
  end

  NetworkClient.on('tag_game_end') do |d|
    NetworkTagGame._stop
    if d['you_won']
      pbMessage(_INTL("Tag's over! You won with {1} points! A prize is waiting for you.", d['your_score']))
    else
      pbMessage(_INTL("Tag's over! You scored {1} points. {2} won with {3} points.",
                      d['your_score'], d['winner'], d['winner_score']))
    end
    NetworkAuction.show_prize_claim_dialog if NetworkAuth.logged_in?
  end
end

# Everyone runs during a round of Tag, running shoes or not (nothing is saved:
# outside a round it's the normal check)
class Game_Player
  alias __tag_can_run? can_run? unless method_defined?(:__tag_can_run?)

  def can_run?
    return __tag_can_run? unless NetworkTagGame.active? && !$player.has_running_shoes
    return @move_speed > 3 if @move_route_forcing
    return false if @bumping
    return false if $game_temp.in_menu || $game_temp.in_battle ||
                    $game_temp.message_window_showing || pbMapInterpreterRunning?
    return false if jumping?
    return false if pbTerrainTag.must_walk
    ($PokemonSystem.runstyle == 1) ^ Input.press?(Input::BACK)
  end
end
