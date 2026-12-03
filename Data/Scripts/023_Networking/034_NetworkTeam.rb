#===============================================================================
# NetworkTeam — two players team up: one leads, one helps (ServerStuff/
# handlers/team.js). Battles either of them starts are fought together
# (035_NetworkCoopBattle.rb).
#
#   - Start menu > SERVER > Team Up: pick someone on your map to be the
#     leader; they're asked to accept. Team Up again to leave the team.
#   - Tether: when the two end up on different maps (the leader went through
#     a door, or the helper wandered off), the helper is pulled to the leader
#     after 3 seconds.
#   - Options > Follow the Leader (helper only): the helper's character walks
#     behind the leader on its own, like a following Pokémon, passing through
#     events (maps can differ between two players' games, so the helper
#     mustn't get stuck on, or set off, an event that isn't on the leader's
#     screen). Walking through is switched back off as soon as the option is
#     turned off or the team ends.
#   - A Gym badge the initiator wins in a team battle is given to the partner
#     too (coop_badge), if they haven't got it yet.
#===============================================================================
module NetworkTeam
  TETHER_DELAY = 3.0   # seconds before the helper is pulled to the leader's map
  INVITE_WAIT  = 30.0  # seconds to wait for the leader to answer
  TRAIL_LEN    = 8
  BADGE_NAMES  = %w[Zephyr Hive Plain Fog Storm Mineral Glacier Rising
                    Boulder Cascade Thunder Rainbow Soul Marsh Volcano Earth]

  @team        = nil   # { leader:, helper: }
  @invite      = nil   # name of a player asking us to lead
  @tether      = nil   # { map_id:, x:, y:, dir:, at: }
  @trail       = []    # the leader's last tiles on this map [[x, y, time], ...]
  @trail_map   = nil
  @through_set = false
  @prev_through = false
  @messages    = []    # shown when the player is free
  @badge_watch = nil   # { before: [...], until: } after a team battle win

  module_function

  def team;      return @team; end
  def teamed?;   return !@team.nil?; end
  def leader?;   return @team && @team[:leader].casecmp?(NetworkAuth.username.to_s); end
  def helper?;   return @team && !leader?; end

  def partner
    return nil if !@team
    return leader? ? @team[:helper] : @team[:leader]
  end

  def busy?
    return true unless $scene.is_a?(Scene_Map)
    return true if $game_temp&.in_battle || $game_temp&.in_menu || $game_temp&.message_window_showing
    return true if $game_system&.map_interpreter&.running?
    return true if $game_temp&.player_transferring || $game_temp&.in_mini_update
    return false
  end

  #-----------------------------------------------------------------------------
  # Start menu > SERVER > Team Up
  #-----------------------------------------------------------------------------
  def menu
    if @team
      text = leader? ? _INTL("You're leading a team with {1}.", @team[:helper]) :
                       _INTL("You're in {1}'s team.", @team[:leader])
      cmd = pbMessage(text, [_INTL("Leave team"), _INTL("Cancel")], 2)
      NetworkClient.send_msg({ action: 'team_leave' }) if cmd == 0
      return
    end
    names = nil
    NetworkClient.on('team_candidates') { |d| names = d['players'] || [] }
    NetworkClient.send_msg({ action: 'team_candidates' })
    200.times do
      Graphics.update; Input.update; NetworkClient.update
      break if names
    end
    NetworkClient.off('team_candidates')
    if !names
      pbMessage(_INTL("No response from the server."))
      return
    end
    if names.empty?
      pbMessage(_INTL("There's nobody on this map to team up with."))
      return
    end
    cmds = names + [_INTL("Cancel")]
    choice = pbMessage(_INTL("Who should lead the team?"), cmds, cmds.length)
    return if choice < 0 || choice >= names.length
    ask(names[choice])
  end

  # Asks target to lead; waits for the answer
  def ask(target)
    result = nil
    NetworkClient.on('team_formed')  { |_| result = :formed }
    NetworkClient.on('team_refused') { |_| result = :refused }
    NetworkClient.on('team_error')   { |d| result = d['message'].to_s }
    NetworkClient.send_msg({ action: 'team_request', target: target })
    toast(_INTL("Waiting for {1}... (B to stop)", target))
    start = System.uptime
    loop do
      Graphics.update; Input.update; NetworkClient.update
      update_toast
      break if result
      break if System.uptime - start > INVITE_WAIT
      if Input.trigger?(Input::BACK)
        result = :stopped
        break
      end
    end
    %w[team_formed team_refused team_error].each { |e| NetworkClient.off(e) }
    _register_callbacks   # team_formed / team_error are listened for all the time too
    clear_toast
    case result
    when :formed  then pbMessage(_INTL("{1} is your team leader now!", target))
    when :refused then pbMessage(_INTL("{1} said no.", target))
    when :stopped, nil then pbMessage(_INTL("{1} didn't answer.", target)) if result.nil?
    else pbMessage(result)
    end
  end

  #-----------------------------------------------------------------------------
  # Each frame
  #-----------------------------------------------------------------------------
  def update
    if !NetworkClient.connected? || !NetworkAuth.logged_in?
      lost("You're offline, so your team was ended.") if @team
      return
    end
    update_toast
    update_through
    return if !$scene.is_a?(Scene_Map)
    record_trail
    check_badges
    return if busy?
    if @invite
      from = @invite
      @invite = nil
      ans = pbMessage(_INTL("{1} wants to team up with you as the leader!", from),
                      [_INTL("Accept"), _INTL("Decline")], 2)
      NetworkClient.send_msg({ action: 'team_reply', from: from, accept: ans == 0 })
      return
    end
    if (msg = @messages.shift)
      pbMessage(msg)
      return
    end
    do_tether
  end

  def lost(reason)
    @team = nil
    @tether = nil
    @trail.clear
    update_through
    @messages.push(_INTL(reason)) if reason
  end

  #-----------------------------------------------------------------------------
  # Tether: the helper is pulled to the leader's map
  #-----------------------------------------------------------------------------
  def do_tether
    t = @tether
    return if !t || !helper?
    if $game_map.map_id == t[:map_id]
      @tether = nil
      clear_toast
      return
    end
    left = t[:at] - System.uptime
    if left > 0
      toast(_INTL("Joining {1} in {2}...", @team[:leader], left.ceil))
      return
    end
    @tether = nil
    clear_toast
    $game_temp.player_new_map_id    = t[:map_id]
    $game_temp.player_new_x         = t[:x]
    $game_temp.player_new_y         = t[:y]
    $game_temp.player_new_direction = t[:dir]
    $game_temp.player_transferring  = true
  end

  #-----------------------------------------------------------------------------
  # Follow the Leader
  #-----------------------------------------------------------------------------
  def follow_on?
    return $PokemonSystem && $PokemonSystem.follow_leader == 0
  end

  # The helper is walking behind the leader right now
  def following?
    return false if !helper? || !follow_on? || !$scene.is_a?(Scene_Map)
    return false if !NetworkClient.connected?
    return !leader_spot.nil?
  end

  # [x, y, direction] of the leader if they're on this map
  def leader_spot
    return nil if !@team
    return NetworkOverworld.peer_spot(@team[:leader])
  end

  def record_trail
    if @trail_map != $game_map.map_id
      @trail.clear
      @trail_map = $game_map.map_id
    end
    spot = leader_spot
    return if !spot
    last = @trail.last
    return if last && last[0] == spot[0] && last[1] == spot[1]
    @trail.push([spot[0], spot[1], System.uptime])
    @trail.shift while @trail.length > TRAIL_LEN
  end

  # Running when the leader runs (or rides)
  def follow_fast?
    return false if @trail.length < 2
    return (@trail[-1][2] - @trail[-2][2]) < 0.22
  end

  OFFSETS = { 2 => [0, -1], 4 => [1, 0], 6 => [-1, 0], 8 => [0, 1] }
  DIR_OF  = { [0, 1] => 2, [-1, 0] => 4, [1, 0] => 6, [0, -1] => 8 }

  # Called instead of reading the arrow keys (Game_Player#update_command_new)
  def follow_step(player)
    spot = leader_spot
    return if !spot
    lx, ly, ldir = spot
    target = if @trail.length >= 2
               @trail[-2][0, 2]
             else
               off = OFFSETS[ldir] || [0, -1]
               [lx + off[0], ly + off[1]]
             end
    if player.x == target[0] && player.y == target[1]
      player.send(:turn_generic, ldir) if ldir && player.direction != ldir && !player.moving?
      return
    end
    dx = target[0] - player.x
    dy = target[1] - player.y
    if dx.abs + dy.abs > 3
      player.moveto(target[0], target[1])   # fell behind: catch up
      $game_temp.followers.put_followers_on_player rescue nil
      return
    end
    steps = []
    steps.push([dx <=> 0, 0]) if dx != 0
    steps.push([0, dy <=> 0]) if dy != 0
    steps.reverse! if dy.abs > dx.abs
    step = steps.find { |sx, sy| !(player.x + sx == lx && player.y + sy == ly) }
    return if !step
    player.move_generic(DIR_OF[step])
  end

  # Walking through events while following, and back off afterwards
  def update_through
    return if !$game_player
    if following?
      if !@through_set
        @prev_through = $game_player.through
        @through_set  = true
      end
      $game_player.through = true
    elsif @through_set
      $game_player.through = @prev_through || false
      @through_set = false
    end
  end

  #-----------------------------------------------------------------------------
  # Badges from team battles
  #-----------------------------------------------------------------------------
  # The initiator of a won team battle watches for a badge the event hands
  # out afterwards (events give badges with their own commands, after
  # TrainerBattle.start returns)
  def watch_badges
    @badge_watch = { before: $player.badges.clone, until: System.uptime + 90 }
  end

  def check_badges
    w = @badge_watch
    return if !w
    if System.uptime > w[:until] || !@team
      @badge_watch = nil
      return
    end
    $player.badges.each_with_index do |got, i|
      next if !got || w[:before][i]
      w[:before][i] = true
      NetworkClient.send_msg({ action: 'coop_badge', badge: i, name: badge_name(i) })
    end
  end

  def badge_name(i)
    return BADGE_NAMES[i] ? _INTL("{1} Badge", BADGE_NAMES[i]) : _INTL("Badge {1}", i + 1)
  end

  def got_badge(d)
    i = d['badge'].to_i
    return if i < 0 || $player.badges[i]
    $player.badges[i] = true
    @messages.push(_INTL("\\me[Badge get]You got the {1} too, for helping {2}!", badge_name(i), d['from']))
  end

  #-----------------------------------------------------------------------------
  # A line of text across the top of the screen
  #-----------------------------------------------------------------------------
  def toast(text)
    return if @toast_text == text && @toast && !@toast.disposed?
    clear_toast
    @toast_text = text
    @toast_vp = Viewport.new(0, 0, Graphics.width, 20)
    @toast_vp.z = 99_999
    @toast = Sprite.new(@toast_vp)
    @toast.bitmap = Bitmap.new(Graphics.width, 20)
    @toast.bitmap.fill_rect(0, 0, Graphics.width, 20, Color.new(0, 0, 0, 160))
    pbSetSmallFont(@toast.bitmap)
    pbDrawOutlineText(@toast.bitmap, 0, 0, Graphics.width, 20, text, Color.new(248, 248, 248), Color.new(32, 32, 32), 1)
    @toast_until = System.uptime + 3
  end

  def update_toast
    clear_toast if @toast && System.uptime > (@toast_until || 0) && !@tether
  end

  def clear_toast
    if @toast
      @toast.bitmap&.dispose
      @toast.dispose
      @toast_vp&.dispose
    end
    @toast = @toast_vp = @toast_text = nil
  end

  #-----------------------------------------------------------------------------
  # Server events
  #-----------------------------------------------------------------------------
  def _register_callbacks
    NetworkClient.off('team_formed')
    NetworkClient.on('team_formed') do |d|
      @team = { leader: d['leader'].to_s, helper: d['helper'].to_s }
      @trail.clear
      toast(_INTL("Team up: {1} leads, {2} helps!", @team[:leader], @team[:helper]))
    end
    NetworkClient.off('team_error')
    NetworkClient.on('team_error') { |d| @messages.push(d['message'].to_s) }
  end

  def _register_static_callbacks
    _register_callbacks
    NetworkClient.on('team_invite')    { |d| @invite = d['from'].to_s if !@team }
    NetworkClient.on('team_disbanded') { |d| lost(d['reason'].to_s) }
    NetworkClient.on('team_tether') do |d|
      next if !helper?
      @tether = { map_id: d['map_id'].to_i, x: d['x'].to_i, y: d['y'].to_i,
                  dir: (d['direction'] || 2).to_i, at: System.uptime + TETHER_DELAY }
    end
    NetworkClient.on('coop_badge') { |d| got_badge(d) }
  end
end

NetworkTeam._register_static_callbacks

EventHandlers.add(:on_frame_update, :network_team, proc { NetworkTeam.update })

#-------------------------------------------------------------------------------
# The helper's character while following: moved by NetworkTeam.follow_step
# instead of the arrow keys, at the leader's pace, and setting off no events
#-------------------------------------------------------------------------------
class Game_Player < Game_Character
  alias __team__update_command_new update_command_new unless method_defined?(:__team__update_command_new)
  def update_command_new
    if NetworkTeam.following? && !$PokemonGlobal.forced_movement? &&
       !pbMapInterpreterRunning? && !$game_temp.message_window_showing &&
       !$game_temp.in_mini_update && !$game_temp.in_menu
      return NetworkTeam.follow_step(self)
    end
    __team__update_command_new
  end

  alias __team__can_run? can_run? unless method_defined?(:__team__can_run?)
  def can_run?
    return NetworkTeam.follow_fast? if NetworkTeam.following? && !@move_route_forcing
    return __team__can_run?
  end

  %i[check_event_trigger_here check_event_trigger_there check_event_trigger_touch
     pbCheckEventTriggerFromDistance].each do |m|
    orig = :"__team__#{m}"
    alias_method orig, m unless method_defined?(orig)
    define_method(m) do |*args|
      return false if NetworkTeam.following?
      send(orig, *args)
    end
  end
end

#-------------------------------------------------------------------------------
# Options > Follow the Leader (off by default)
#-------------------------------------------------------------------------------
class PokemonSystem
  attr_writer :follow_leader
  def follow_leader; @follow_leader ||= 1; end   # 0 = on, 1 = off
end

MenuHandlers.add(:options_menu, :follow_leader, {
  "name"        => _INTL("Follow the Leader"),
  "order"       => 77,
  "type"        => EnumOption,
  "parameters"  => [_INTL("On"), _INTL("Off")],
  "description" => _INTL("In a team, walk behind your team leader automatically."),
  "get_proc"    => proc { next $PokemonSystem.follow_leader },
  "set_proc"    => proc { |value, _scene|
    $PokemonSystem.follow_leader = value
    NetworkTeam.update_through
  }
})
