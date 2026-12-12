#===============================================================================
# NetworkOverworld — real-time overworld presence for online players.
#
# Each logged-in player on the same map is rendered as a moving character
# sprite (with optional follower and name tag) using the same viewport as
# followers and overworld encounters (Spriteset_Map.viewport / @@viewport1).
#
# THROTTLE: position is sent every MOVE_THROTTLE frames (~6-7 /sec at 40 fps),
#   but only when x/y/direction has actually changed.
# APPEARANCE: character_name, follower_name, follower_hue are included in every
#   move packet (cheap strings).  Server stores and relays them to late arrivals.
# FOLLOWERS: by default a peer's follower is drawn one tile behind them, facing
#   their way (no extra data). While the server says follower sync is on (fewer
#   than 20 players online, ServerStuff/handlers/overworld.js), a move packet
#   also carries fx/fy/fdir, the follower's own tile and facing, but only when
#   it isn't in that usual spot (turned in place, off auto-battling...).
# Settings toggle: Options → "Online Players" (Show / Hide)
#   When hidden, peer data is still tracked in @peers so sprites can be
#   instantly recreated when the setting is turned back on.
#===============================================================================

MOVE_THROTTLE = 6    # frames between position sends

#-------------------------------------------------------------------------------
# Lightweight Game_Character subclass representing a remote player (or their
# follower) in the overworld.  Drives Sprite_Character without needing a real
# RPGMaker map event.
#-------------------------------------------------------------------------------
class OtherPlayerCharacter < Game_Character
  attr_accessor :character_name, :character_hue

  # turning (a ledge hop turns them toward it) checks for events triggered by
  # turning: only Game_Event / Game_Player have that, and another player's
  # sprite triggers nothing here
  def check_event_trigger_after_turning; end
  # Sprite_Character asks every character for its event name (reflections)
  def name; ""; end

  def initialize(data)
    super()
    @character_name = data['character_name'].to_s
    @character_hue  = (data['character_hue'] || 0).to_i
    @direction      = (data['direction'] || 2).to_i
    @move_speed     = 3
    @walk_anime     = true
    @step_anime     = false
    moveto((data['x'] || 0).to_i, (data['y'] || 0).to_i)
  end

  def update_appearance(char_name, hue = 0)
    @character_name = char_name.to_s
    @character_hue  = hue.to_i
  end

  def update_position(x, y, dir)
    moveto(x.to_i, y.to_i)
    @direction = dir.to_i
  end

  # Sprite_Character calls these to position itself on screen.
  # Delegate to the standard Game_Character screen coordinates.
  def screen_z(height = 0)
    super(height)
  end
end

#-------------------------------------------------------------------------------
# Another player, animated on this side from the spots their game sends (no
# extra server data), the way characters move here:
#   - a new spot 1 tile away: they walk there with the walk cycle, at the pace
#     the spots arrive (so walking, running and cycling look right; running /
#     cycling sprites come in character_name as before)
#   - 2 tiles in a line (a ledge): they hop it
#   - further (map edge, teleport, packets missed): they appear there
#   - spots piling up faster than they can be walked: skip to the newest
#   - only the facing changed: they turn on the spot
# (OtherPlayerCharacter itself still just jumps to each spot: the world bosses
# use it that way.)
#-------------------------------------------------------------------------------
class PeerPlayerCharacter < OtherPlayerCharacter
  QUEUE_MAX = 3   # spots waiting before skipping ahead

  def initialize(data)
    super
    @through     = true   # it goes where it's told
    @queue       = []
    @want_dir    = @direction
    @last_change = System.uptime
  end

  def map_id
    return self.map.map_id   # step handlers (grass rustle) use it
  end

  def update_position(x, y, dir)
    x = x.to_i
    y = y.to_i
    @want_dir = dir.to_i
    last = @queue.last || [@x, @y]
    return if [x, y] == last
    now = System.uptime
    gap = now - @last_change
    @step_time = gap.clamp(0.1, 0.4) if gap < 1.0   # their pace
    @last_change = now
    moved
    @queue.push([x, y])
    if @queue.length > QUEUE_MAX
      moveto(*@queue.last)
      @queue.clear
    end
  end

  def update
    if !moving? && !jumping?
      if (spot = @queue.shift)
        step_to(*spot)
      else
        @direction = @want_dir if @want_dir && @want_dir > 0
        idle
      end
    end
    super
  end

  private

  def moved; end   # a new spot came in
  def idle; end    # standing with nothing queued (each frame)

  def step_to(x, y)
    dx = x - @x
    dy = y - @y
    if dx.abs + dy.abs == 1
      @direction = (dx > 0) ? 6 : (dx < 0) ? 4 : (dy > 0) ? 2 : 8
      @move_time = @step_time if @step_time
      @move_initial_x = @x
      @move_initial_y = @y
      @x = x
      @y = y
      @move_timer = 0.0
    elsif (dx == 0 || dy == 0) && dx.abs + dy.abs == 2
      jump(dx, dy)
    else
      moveto(x, y)
    end
  end
end

#-------------------------------------------------------------------------------
# Another player's following Pokémon: walks like PeerPlayerCharacter, plus
#   - it bobs in place like ours (FollowingPkmn::ALWAYS_ANIMATE)
#   - away from its player (follower sync gave its own spot), stopped more
#     than a tile off: it's Auto Battling something on that player's screen,
#     so it hops at it 3 times, like AutoBattle's fight (wild Pokémon are
#     only on their screen)
#-------------------------------------------------------------------------------
class PeerFollowerCharacter < PeerPlayerCharacter
  FIGHT_AFTER = 0.4    # seconds stopped (away from its player) before hopping
  FIGHT_HOPS  = 3
  HOP_EVERY   = 0.9

  attr_accessor :owner      # its player's PeerPlayerCharacter
  attr_accessor :detached   # the last spot came from follower sync

  def initialize(data)
    super
    @step_anime = defined?(FollowingPkmn::ALWAYS_ANIMATE) ? FollowingPkmn::ALWAYS_ANIMATE : true
    @hops = 0
  end

  private

  def moved
    @hops = 0
  end

  def idle
    return if !@detached || !@owner || @hops >= FIGHT_HOPS
    return if (@x - @owner.x).abs + (@y - @owner.y).abs <= 1
    now = System.uptime
    return if now - @last_change < FIGHT_AFTER || now < (@next_hop || 0)
    jump(0, 0)
    @hops += 1
    @next_hop = now + HOP_EVERY
  end
end

#===============================================================================
# NetworkOverworld — module managing peer sprites, throttled sends, and
# server event callbacks.
#===============================================================================
module NetworkOverworld
  # Offsets (dx, dy) to place a follower one tile behind the peer.
  FOLLOWER_OFFSET = { 2 => [0, -1], 4 => [1, 0], 6 => [-1, 0], 8 => [0, 1] }

  # Peer entry structure (values in @peers hash):
  #   { 'x', 'y', 'direction', 'character_name', 'follower_name', 'follower_hue',
  #     :char_obj   => OtherPlayerCharacter,
  #     :foll_obj   => OtherPlayerCharacter | nil }

  @peers           = {}   # username => peer data
  @char_sprites    = {}   # username => Sprite_Character
  @follow_sprites  = {}   # username => Sprite_Character | nil
  @name_sprites    = {}   # username => Sprite (name tag bitmap)
  @peer_roles      = {}   # username => role last used to color their name tag
  @frame_count     = 0
  @current_map_id  = nil
  @last_x          = nil
  @last_y          = nil
  @last_dir        = nil
  @last_char       = nil
  @last_foll       = nil  # [name, hue]
  @pending_teleport = nil  # { map_id:, x:, y: } — set by teleport event, executed in tick
  @follower_sync   = false  # the server wants our follower's spot (see FOLLOWERS above)
  @last_fpos       = nil    # [fx, fy, fdir] last sent, nil = usual spot

  # -------------------------------------------------------------------------
  # Called when the player enters a new map.  Tears down old sprites, sends
  # map_change to the server (which triggers player_left on the old map and
  # returns map_peers for the new map), and registers event callbacks.
  # -------------------------------------------------------------------------
  def self.on_map_enter(map_id, x, y)
    return unless NetworkAuth.logged_in?
    return if map_id == @current_map_id  # already handled this map
    @current_map_id = map_id
    _destroy_all_peers
    _unregister_callbacks
    _register_callbacks
    appearance = _get_my_appearance
    NetworkClient.send_msg({
      action:         'map_change',
      map_id:         map_id,
      x:              x,
      y:              y,
      direction:      $game_player.direction,
      character_name: appearance[:character_name],
      follower_name:  appearance[:follower_name],
      follower_hue:   appearance[:follower_hue]
    })
    # Reset last-sent state so the first move tick always fires a position update
    @last_x = @last_y = @last_dir = @last_char = @last_foll = @last_fpos = nil
  end

  # [x, y, direction] another player was last at on this map (nil = not
  # here). Used by Follow the Leader (034_NetworkTeam.rb).
  def self.peer_spot(username)
    key = @peers.keys.find { |u| u.to_s.casecmp?(username.to_s) }
    return nil if !key
    p = @peers[key]
    return nil if !p['x'].is_a?(Integer) || !p['y'].is_a?(Integer)
    return [p['x'], p['y'], (p['direction'] || 2).to_i]
  end

  # the character drawn for another player on this map (nil = not here or
  # not shown). Minigame Jack's emotes and chats (Plugins/Online Events/14).
  def self.peer_char(username)
    key = @peers.keys.find { |u| u.to_s.casecmp?(username.to_s) }
    key ? @peers[key][':char_obj'] : nil
  end

  # [username, :player | :follower, character] standing on a tile (nil = none,
  # or other players are hidden). A thrown ball stops there (Outlaws:
  # Plugins/Online Events/24 Outlaws/002_Throws.rb).
  def self.peer_at(x, y)
    return nil if $PokemonSystem.show_online_players != 0
    @peers.each do |username, data|
      next if username.to_s == NetworkAuth.username.to_s
      char = data[':char_obj']
      return [username, :player, char] if char && char.x == x && char.y == y
      foll = data[':foll_obj']
      return [username, :follower, foll] if foll && foll.x == x && foll.y == y && foll.opacity > 0
    end
    nil
  end

  # the role their name tag was last drawn with ('outlaw' / 'outlaw:<bounty>' = Steal on)
  def self.peer_role(username)
    key = @peers.keys.find { |u| u.to_s.casecmp?(username.to_s) }
    key ? @peers[key]['role'] : nil
  end

  # -------------------------------------------------------------------------
  # Called from on_frame_update every frame.
  # -------------------------------------------------------------------------
  def self.tick
    return unless NetworkAuth.logged_in?
    # Execute a pending teleport when the overworld scene is fully in control.
    if @pending_teleport && $scene.is_a?(Scene_Map)
      tp = @pending_teleport
      @pending_teleport = nil
      $game_temp.player_new_map_id    = tp[:map_id]
      $game_temp.player_new_x         = tp[:x]
      $game_temp.player_new_y         = tp[:y]
      $game_temp.player_new_direction = $game_player.direction
      $game_temp.player_transferring  = true
      return
    end
    # Catch map changes that the on_enter_map hook may miss (e.g. some transfers)
    current_map = $game_map&.map_id
    if current_map && current_map != @current_map_id
      on_map_enter(current_map, $game_player.x, $game_player.y)
      return
    end
    @frame_count += 1
    _send_position_if_changed if (@frame_count % MOVE_THROTTLE) == 0
    _update_sprites
  end

  # -------------------------------------------------------------------------
  # Called when the "Online Players" setting is toggled.
  # -------------------------------------------------------------------------
  def self.refresh_visibility
    if $PokemonSystem.show_online_players == 1
      # Hide — dispose sprites but keep peer data
      @char_sprites.each_value   { |s| s&.dispose }
      @follow_sprites.each_value { |s| s&.dispose }
      @name_sprites.each_value   { |s| s&.dispose }
      @char_sprites.clear
      @follow_sprites.clear
      @name_sprites.clear
    else
      # Show — rebuild sprites from existing peer data
      @peers.each { |username, data| _build_sprites_for(username, data) }
    end
  end

  private

  # -------------------------------------------------------------------------
  # Register server event callbacks.
  # -------------------------------------------------------------------------
  def self._register_callbacks
    NetworkClient.on('map_peers') do |d|
      @follower_sync = d['follower_sync'] ? true : false
      (d['players'] || []).each { |p| _create_peer(p) }
    end
    NetworkClient.on('follower_sync') do |d|
      @follower_sync = d['on'] ? true : false
      @last_x = nil   # resend (with or without the follower's spot) next tick
    end
    NetworkClient.on('player_arrived') { |d| _create_peer(d) }
    NetworkClient.on('player_moved')   { |d| _update_peer(d) }
    NetworkClient.on('player_left')    { |d| _destroy_peer(d['username']) }
    NetworkClient.on('teleport') do |d|
      mid = d['map_id'].to_i
      next if mid <= 0
      @pending_teleport = { map_id: mid, x: d['x'].to_i, y: d['y'].to_i }
    end
    NetworkClient.on('world_event_teleport') do |d|
      min_badges = d['min_badges'].to_i
      if min_badges > 0 && $player.badge_count < min_badges
        pbMessage(_INTL("You need at least #{min_badges} Badge#{min_badges == 1 ? '' : 's'} to join the #{d['event_name']} event!"))
      else
        @pending_teleport = { map_id: d['map_id'].to_i, x: d['x'].to_i, y: d['y'].to_i }
      end
    end
    NetworkClient.on('set_invisible') do |d|
      $game_player.transparent = d['value'] ? true : false
    end
  end

  def self._unregister_callbacks
    %w[map_peers follower_sync player_arrived player_moved player_left teleport set_invisible world_event_teleport].each do |ev|
      NetworkClient.off(ev)
    end
  end

  # -------------------------------------------------------------------------
  # Build the local player's current appearance hash.
  # -------------------------------------------------------------------------
  def self._get_my_appearance
    char_name = $game_player.character_name
    follower  = $PokemonGlobal.followers&.first
    {
      character_name: char_name.to_s,
      follower_name:  follower ? follower.character_name.to_s : nil,
      follower_hue:   follower ? (follower.character_hue || 0).to_i : 0
    }
  end

  # -------------------------------------------------------------------------
  # Send current position + appearance if anything changed since last send.
  # -------------------------------------------------------------------------
  def self._send_position_if_changed
    x   = $game_player.x
    y   = $game_player.y
    dir = $game_player.direction
    app = _get_my_appearance
    foll_key = [app[:follower_name], app[:follower_hue]]
    fpos = _my_follower_spot(x, y, dir)
    return if x == @last_x && y == @last_y && dir == @last_dir &&
              app[:character_name] == @last_char && foll_key == @last_foll &&
              fpos == @last_fpos
    msg = {
      action:         'move',
      x:              x,
      y:              y,
      direction:      dir,
      character_name: app[:character_name],
      follower_name:  app[:follower_name],
      follower_hue:   app[:follower_hue]
    }
    msg[:fx], msg[:fy], msg[:fdir] = fpos if fpos
    NetworkClient.send_msg(msg)
    @last_fpos = fpos
    @last_x    = x
    @last_y    = y
    @last_dir  = dir
    @last_char = app[:character_name]
    @last_foll = foll_key
  end

  # Our follower's [x, y, direction] when follower sync is on and it isn't in
  # the usual spot (one tile behind us, facing our way); nil otherwise.
  def self._my_follower_spot(x, y, dir)
    return nil if !@follower_sync || !$PokemonGlobal.followers&.first
    ev = ($game_temp.followers.get_follower_by_index(0) rescue nil)
    return nil if !ev || ev.map.map_id != $game_map.map_id
    offset = FOLLOWER_OFFSET[dir] || [0, -1]
    return nil if ev.x == x + offset[0] && ev.y == y + offset[1] && ev.direction == dir
    return [ev.x, ev.y, ev.direction]
  end

  # -------------------------------------------------------------------------
  # Create a peer entry and its sprites.
  # -------------------------------------------------------------------------
  def self._create_peer(data)
    username = data['username']
    return unless username
    return if username == NetworkAuth.username  # never render self
    _destroy_peer(username) if @peers[username] # replace stale entry
    char_obj = PeerPlayerCharacter.new(data)
    foll_obj = _make_follower_obj(data, char_obj) if data['follower_name']
    @peers[username] = data.merge(':char_obj' => char_obj, ':foll_obj' => foll_obj)
    _build_sprites_for(username, @peers[username]) if $PokemonSystem.show_online_players == 0
  end

  # Create the Sprite_Character (and name/follower sprites) for an existing peer.
  def self._build_sprites_for(username, data)
    vp = Spriteset_Map.viewport
    return unless vp
    char_obj = data[':char_obj']
    foll_obj = data[':foll_obj']
    @char_sprites[username]   = Sprite_Character.new(vp, char_obj)
    @follow_sprites[username] = foll_obj ? Sprite_Character.new(vp, foll_obj) : nil
    @name_sprites[username]   = _make_name_sprite(username, data['role'], vp)
    @peer_roles[username]     = data['role']
  end

  # -------------------------------------------------------------------------
  # Update an existing peer's position and appearance.
  # -------------------------------------------------------------------------
  def self._update_peer(data)
    username = data['username']
    return unless username && @peers[username]
    peer = @peers[username]
    old_spot = [peer['x'], peer['y']]   # their last spot (their sprite may still be walking to it)
    peer.merge!(data)
    char_obj = peer[':char_obj']
    char_obj.update_position(data['x'], data['y'], data['direction'])
    char_obj.update_appearance(data['character_name'], 0) if data['character_name']
    # Re-color the name tag if the peer's role changed since we last drew it
    # (e.g. they claimed or lost the King of the Hill title while already on-screen).
    if data['role'] && data['role'] != @peer_roles[username] && @name_sprites[username]
      vp = Spriteset_Map.viewport
      if vp
        @name_sprites[username]&.dispose
        @name_sprites[username] = _make_name_sprite(username, data['role'], vp)
        @peer_roles[username]   = data['role']
      end
    end
    if peer[':foll_obj']
      # a different Pokémon following now (swapped, or theirs was stolen)
      if data['follower_name'] && data['follower_name'].to_s != peer[':foll_obj'].character_name
        peer[':foll_obj'].update_appearance(data['follower_name'], data['follower_hue'] || 0)
      end
      # no follower sync and they only turned: a follower stays where it is
      # (it doesn't swing round behind them)
      turned_only = !@follower_sync && [data['x'], data['y']] == old_spot
      _reposition_follower(peer[':foll_obj'], char_obj, data) unless turned_only
    elsif data['follower_name']
      # Follower just appeared — create its object and sprite
      foll_obj = _make_follower_obj(data, char_obj)
      peer[':foll_obj'] = foll_obj
      if @char_sprites[username] && $PokemonSystem.show_online_players == 0
        @follow_sprites[username] = Sprite_Character.new(Spriteset_Map.viewport, foll_obj)
      end
    end
    if !data['follower_name'] && peer[':foll_obj']
      # Follower dismissed
      @follow_sprites[username]&.dispose
      @follow_sprites[username] = nil
      peer[':foll_obj'] = nil
    end
  end

  # -------------------------------------------------------------------------
  # Remove a peer and dispose all its sprites.
  # -------------------------------------------------------------------------
  def self._destroy_peer(username)
    return unless username
    @char_sprites[username]&.dispose
    @follow_sprites[username]&.dispose
    @name_sprites[username]&.dispose
    @char_sprites.delete(username)
    @follow_sprites.delete(username)
    @name_sprites.delete(username)
    @peer_roles.delete(username)
    @peers.delete(username)
  end

  def self._destroy_all_peers
    @peers.keys.each { |u| _destroy_peer(u) }
  end

  # -------------------------------------------------------------------------
  # Every-frame sprite update: animate walk cycles and reposition name tags.
  # -------------------------------------------------------------------------
  def self._update_sprites
    return if @peers.empty?
    @char_sprites.each do |username, sprite|
      next unless sprite && !sprite.disposed?
      next unless @peers[username]
      @peers[username][':char_obj']&.update   # walk / hop / turn (PeerPlayerCharacter)
      sprite.update
      foll_sprite = @follow_sprites[username]
      if foll_sprite && !foll_sprite.disposed?
        @peers[username][':foll_obj']&.update   # walk / bob / hop (PeerFollowerCharacter)
        foll_sprite.update
      end
      name_sprite = @name_sprites[username]
      if name_sprite && !name_sprite.disposed?
        name_sprite.x = sprite.x - (name_sprite.bitmap&.width || 0) / 2
        name_sprite.y = sprite.y - 40
        name_sprite.z = sprite.z + 1
      end
    end
  end

  # -------------------------------------------------------------------------
  # Helpers
  # -------------------------------------------------------------------------

  # Build a follower OtherPlayerCharacter offset one tile behind the peer.
  # (or on its own tile, when the packet has fx/fy)
  def self._make_follower_obj(data, char_obj)
    x, y, dir = _follower_spot(data, char_obj)
    foll_data = {
      'x'             => x,
      'y'             => y,
      'direction'     => dir,
      'character_name'=> data['follower_name'].to_s,
      'character_hue' => (data['follower_hue'] || 0).to_i
    }
    foll = PeerFollowerCharacter.new(foll_data)
    foll.owner    = char_obj
    foll.detached = _synced_spot?(data)
    return foll
  end

  # Reposition an existing follower object: its own tile if this packet has
  # one (follower sync), otherwise behind its peer.
  def self._reposition_follower(foll_obj, char_obj, data = {})
    foll_obj.detached = _synced_spot?(data) if foll_obj.respond_to?(:detached=)
    foll_obj.update_position(*_follower_spot(data, char_obj))
  end

  def self._synced_spot?(data)
    return data['fx'].is_a?(Integer) && data['fy'].is_a?(Integer)
  end

  # [x, y, direction] for a peer's follower from one packet. Uses the packet's
  # spot, not the peer's sprite, which may still be walking to it.
  def self._follower_spot(data, char_obj)
    dir = (data['direction'] || char_obj.direction || 2).to_i
    if _synced_spot?(data)
      return [data['fx'], data['fy'], (data['fdir'] || dir).to_i]
    end
    px = data['x'].is_a?(Integer) ? data['x'] : char_obj.x
    py = data['y'].is_a?(Integer) ? data['y'] : char_obj.y
    offset = FOLLOWER_OFFSET[dir] || [0, -1]
    return [px + offset[0], py + offset[1], dir]
  end

  # Create a small name-tag sprite above the peer.
  # role: 'admin' => purple, 'mod' => pink, 'king' => yellow, 'tag_it' => red
  # (currently "It" in the Tag minigame), anything else => white
  def self._make_name_sprite(username, role, viewport)
    text_color = case role
                 when 'admin'  then Color.new(180, 80, 255, 255)
                 when 'mod'    then Color.new(255, 105, 180, 255)
                 when 'king'   then Color.new(255, 215, 0, 255)
                 when 'tag_it' then Color.new(255, 60, 60, 255)
                 when /\Aoutlaw/ then Color.new(235, 30, 30, 255)   # Steal on (Outlaws)
                 else               Color.new(255, 255, 255, 255)
                 end
    # Outlaws: 'outlaw:<bounty>' shows the bounty after the name
    label = username.to_s
    if role.to_s =~ /\Aoutlaw:(\d+)\z/ && $1.to_i > 0
      label = "#{label} $#{$1.to_i.to_s_formatted}"
    end
    font_size = 16
    padding   = 4
    bmp       = Bitmap.new(label.length * (font_size / 2 + 2) + padding * 2, font_size + padding)
    bmp.font.size    = font_size
    bmp.font.bold    = false
    bmp.font.color   = Color.new(0, 0, 0, 200)
    bmp.draw_text(1, 1, bmp.width, font_size, label, 1)
    bmp.font.color   = text_color
    bmp.draw_text(0, 0, bmp.width, font_size, label, 1)
    sprite         = Sprite.new(viewport)
    sprite.bitmap  = bmp
    sprite.ox      = bmp.width / 2
    sprite.oy      = 0
    sprite
  end
end

#-------------------------------------------------------------------------------
# Hooks
#-------------------------------------------------------------------------------
EventHandlers.add(:on_enter_map, :network_overworld_enter,
  # (the hook hands over the map we LEFT; the map we're on now is $game_map's)
  proc { |_old_map_id|
    NetworkOverworld.on_map_enter($game_map.map_id, $game_player.x, $game_player.y) if NetworkClient.connected? && $game_map
  }
)

EventHandlers.add(:on_frame_update, :network_overworld_tick,
  proc { NetworkOverworld.tick if NetworkClient.connected? }
)
