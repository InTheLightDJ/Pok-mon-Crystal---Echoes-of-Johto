#===============================================================================
# Thrown balls, seen by everyone on the map, and stealing followers with them
# (Field Throw: Plugins/Gameplay Extras/11 Field Throw calls in here)
#
#   - every ball thrown on the map is sent to the server (field_throw) and
#     everyone else on the map sees it fly from the thrower and land: break,
#     bounce, or wobble and click / pop open
#   - a ball now stops at other players and their followers too:
#       a player          it bounces off (with Steal on, both of you: pelting)
#       their follower    both Steal on: a steal attempt (normal catch odds,
#                         the ball's own bonuses; it's their Pokémon at full
#                         strength). Otherwise it bounces off. Only the right
#                         ball works on a special Pokémon (ball_fits?, checked
#                         by its trainer's game): the wrong one bounces off.
#   - a missed ball breaking in a town with Steal on: littering
#===============================================================================
module OutlawThrow
  PeerTarget = Struct.new(:username, :kind, :char)
  SPECIAL_BALLS = [:BLOODBALL, :BEASTBALL]

  module_function

  # can this ball take this Pokémon? A blood Pokémon only goes in a Blood
  # Ball, an Ultra Beast only in a Beast Ball, and those two balls work on
  # nothing else.
  def ball_fits?(pkmn, ball)
    ball = ball.to_s.upcase.to_sym
    sp = pkmn.species
    blood = if defined?(Crafting) && Crafting.respond_to?(:blood?)
              Crafting.blood?(sp)
            else
              sp.to_s.start_with?("BLOOD")
            end
    return ball == :BLOODBALL if blood
    beast = (GameData::Species.get(sp).has_flag?("UltraBeast") rescue false)
    return ball == :BEASTBALL if beast
    !SPECIAL_BALLS.include?(ball)
  end

  def peer_at(x, y)
    return nil unless defined?(NetworkOverworld) && NetworkOverworld.respond_to?(:peer_at)
    hit = NetworkOverworld.peer_at(x, y)
    hit ? PeerTarget.new(*hit) : nil
  end

  def online?; defined?(NetworkAuth) && NetworkAuth.logged_in?; end

  # everyone else on the map sees this ball
  def share(ball, tiles, outcome, shakes = 0)
    return unless online?
    NetworkClient.send_msg({ action: "field_throw", x: $game_player.x, y: $game_player.y, dir: $game_player.direction,
                             ball: ball.to_s, tiles: tiles.to_i, outcome: outcome, shakes: shakes.to_i })
  end

  def outlaw_peer?(username)
    NetworkOverworld.respond_to?(:peer_role) && NetworkOverworld.peer_role(username).to_s.start_with?("outlaw")
  end

  # the bounty showing on their name (0 = none)
  def peer_bounty(username)
    return 0 unless NetworkOverworld.respond_to?(:peer_role)
    NetworkOverworld.peer_role(username).to_s[/\Aoutlaw:(\d+)\z/, 1].to_i
  end

  def town?
    defined?(OutlawHunters) && OutlawHunters::TOWNS.include?($game_map.map_id)
  end

  def missed
    return unless Outlaw.steal_on? && online? && town?
    NetworkClient.send_msg({ action: "outlaw_crime", kind: "litter" })
  end

  #-----------------------------------------------------------------------------
  # The ball hit another player or their follower
  #-----------------------------------------------------------------------------
  def throw_at_peer(ball, pt, tiles)
    if pt.kind == :player
      share(ball, tiles, "bounce")
      FieldThrow.fly(ball, pt.char, tiles)
      FieldThrow.bounce(ball, pt.char)
      FieldThrow.shatter
      if Outlaw.steal_on? && outlaw_peer?(pt.username)
        NetworkClient.send_msg({ action: "outlaw_crime", kind: "pelt", target: pt.username })
      end
      return
    end
    unless Outlaw.steal_on? && outlaw_peer?(pt.username)
      share(ball, tiles, "bounce")
      FieldThrow.fly(ball, pt.char, tiles)
      FieldThrow.bounce(ball, pt.char)
      FieldThrow.shatter
      if !Outlaw.steal_on?
        pbMessage(_INTL("That's {1}'s Pokémon! (To steal, turn Steal on in Options.)", pt.username))
      else
        pbMessage(_INTL("That's {1}'s Pokémon! They don't have Steal on.", pt.username))
      end
      return
    end
    unless Outlaw.robbable?
      share(ball, tiles, "bounce")
      FieldThrow.fly(ball, pt.char, tiles)
      FieldThrow.bounce(ball, pt.char)
      FieldThrow.shatter
      pbMessage(_INTL("You need at least 2 Pokémon that can battle to steal. Nobody could steal from you!"))
      return
    end
    steal(ball, pt, tiles)
  end

  def wait_for(event, seconds)
    result = nil
    cb = NetworkClient.on(event) { |d| result = d }
    t = System.uptime
    yield if block_given?
    until result || System.uptime - t > seconds
      Graphics.update
      Input.update
      NetworkClient.update
      pbUpdateSceneMap
    end
    NetworkClient.remove(event, cb)
    result
  end

  def steal(ball, pt, tiles)
    victim = pt.username
    target = nil
    target = wait_for("steal_target", 8) do
      NetworkClient.send_msg({ action: "steal_throw", target: victim, ball: ball.to_s })
      FieldThrow.fly(ball, pt.char, tiles)
    end
    pkmn = target && target["ok"] ? (NetworkTrade.deserialize_pokemon(target["pokemon"]) rescue nil) : nil
    unless pkmn
      share(ball, tiles, "bounce")
      FieldThrow.bounce(ball, pt.char)
      FieldThrow.shatter
      pbMessage(refusal(target && target["reason"], victim))
      return
    end
    unless ball_fits?(pkmn, ball)          # (their game checks this too)
      NetworkClient.send_msg({ action: "steal_catch", token: target["token"], caught: false, wrong_ball: true })
      share(ball, tiles, "bounce")
      FieldThrow.bounce(ball, pt.char)
      FieldThrow.shatter
      pbMessage(refusal("ball", victim))
      return
    end
    calc = FieldThrow::FakeBattle.new(pkmn)
    shakes = calc.pbCaptureCalc(pkmn, calc.foe, nil, ball)
    caught = shakes >= 4
    share(ball, tiles, caught ? "catch" : "broke", [shakes, 3].min)
    FieldThrow.absorb(ball, pt.char)
    FieldThrow.wobble(calc.criticalCapture ? 1 : [shakes, 3].min)
    token = target["token"]
    unless caught
      done = wait_for("steal_done", 4) { NetworkClient.send_msg({ action: "steal_catch", token: token, caught: false, shakes: shakes }) }
      broke_free(ball, pt)
      pbMessage(_INTL("Oh no! {1}'s {2} broke free!", victim, pkmn.name))
      return
    end
    done = wait_for("steal_done", 10) { NetworkClient.send_msg({ action: "steal_catch", token: token, caught: true, shakes: shakes }) }
    if done && done["ok"]
      pbSEPlay("Battle catch click")
      FieldThrow.fade_ball_tone
      FieldThrow.dispose_sprite
      pbMEPlay(pbGetWildCaptureME)
      pbMessage(_INTL("Gotcha! You stole {1}'s {2}!", victim, pkmn.name) + "\\wtnp[30]")
      pbMessage(_INTL("Stay online and keep away from {1} for an hour and {2} is yours. If they tag you, or you log off, it goes back!", victim, pkmn.name))
      pt.char.opacity = 255 if pt.char
    else
      broke_free(ball, pt)
      pbMessage(_INTL("{1} wriggled out of the ball and ran back to {2}!", pkmn.name, victim))
    end
  ensure
    pt.char.opacity = 255 if pt && pt.char
  end

  def broke_free(ball, pt)
    FieldThrow.instance_variable_set(:@sprite_open, true)
    FieldThrow.set_ball_frame(0, true) rescue nil
    pbSEPlay("Battle recall")
    FieldThrow.appear(pt.char) if pt.char
    FieldThrow.dispose_sprite
  end

  def refusal(reason, victim)
    case reason.to_s
    when "target_off" then _INTL("{1} doesn't have Steal on. The ball bounced off.", victim)
    when "off"        then _INTL("You need Steal on to do that.")
    when "far"        then _INTL("Too far away! The ball bounced off.")
    when "protected"  then _INTL("{1}'s Pokémon is on guard right now. The ball bounced off!", victim)
    when "last"       then _INTL("That's {1}'s last Pokémon. It clung to its trainer!", victim)
    when "busy"       then _INTL("{1} is busy. The ball bounced off.", victim)
    when "max"        then _INTL("You're already holding two stolen Pokémon. Lie low for a while!")
    when "again"      then _INTL("You're already holding one of {1}'s Pokémon!", victim)
    when "jail"       then _INTL("Not from in here.")
    when "nowhere"    then _INTL("You can't steal here.")
    when "ball"       then _INTL("{1}'s Pokémon knocked the ball away! That ball won't work on it.", victim)
    else _INTL("The ball bounced off and broke!")
    end
  end
end

#===============================================================================
# Other players' balls, flying on our screen (map tiles, so they scroll)
#===============================================================================
class OutlawPeerBall
  BALL_SIZE = 40
  DIRS = { 2 => [0, 1], 4 => [-1, 0], 6 => [1, 0], 8 => [0, -1] }

  def initialize(d, viewport)
    @x = d["x"].to_i
    @y = d["y"].to_i
    dx, dy = DIRS[d["dir"].to_i] || [0, 1]
    @dx = dx
    @dy = dy
    @tiles = [d["tiles"].to_i, 1].max
    @tx = @x + (dx * @tiles)
    @ty = @y + (dy * @tiles)
    @outcome = d["outcome"].to_s
    @shakes = d["shakes"].to_i.clamp(0, 3)
    @ball = d["ball"].to_s
    @t0 = System.uptime
    @fly = 0.18 + (0.06 * @tiles)
    @sprite = Sprite.new(viewport)
    @sprite.z = 2000
    @open = false
    @bitmaps = {}
    frame(0)
    pbSEPlay("Battle throw", 60) rescue nil
  end

  def disposed?; @sprite.nil?; end

  def dispose
    @sprite&.dispose
    @sprite = nil
    @bitmaps.each_value { |b| b.dispose unless b.disposed? }
    @bitmaps.clear
  end

  def frame(n, open = @open)
    file = sprintf("Graphics/Battle animations/ball_%s%s", @ball, open ? "_open" : "")
    file = sprintf("Graphics/Battle animations/ball_POKEBALL%s", open ? "_open" : "") unless pbResolveBitmap(file)
    @bitmaps[file] ||= Bitmap.new(file)
    bmp = @bitmaps[file]
    @sprite.bitmap = bmp
    size = bmp.height
    @sprite.src_rect.set(bmp.width > size ? n * size : 0, 0, size, size)
    @sprite.ox = size / 2
    @sprite.oy = size / 2
  end

  # the middle of a tile on screen
  def spot(x, y)
    sx = (((x * Game_Map::REAL_RES_X) - $game_map.display_x) / Game_Map::X_SUBPIXELS).round + 16
    sy = (((y * Game_Map::REAL_RES_Y) - $game_map.display_y) / Game_Map::Y_SUBPIXELS).round + 16
    [sx, sy]
  end

  def update
    return if disposed?
    t = System.uptime - @t0
    sx, sy = spot(@x, @y)
    ex, ey = spot(@tx, @ty)
    if t < @fly                                   # the arc
      k = t / @fly
      @sprite.x = sx + ((ex - sx) * k)
      @sprite.y = sy + ((ey - sy) * k) - (Math.sin(k * Math::PI) * (14 + (@tiles * 4)))
      @sprite.angle = -720 * k
      return
    end
    @sprite.angle = 0
    @sprite.x = ex
    t -= @fly
    case @outcome
    when "miss", "bounce"
      @sprite.y = ey + 6
      if t < 0.3
        if @outcome == "bounce"
          @sprite.x = ex - (@dx * 16 * t / 0.3)
          @sprite.y = ey + 6 - (@dy * 16 * t / 0.3) - (Math.sin(t / 0.3 * Math::PI) * 12)
        end
        return
      end
      unless @open
        @open = true
        frame(0)
        pbSEPlay("Battle damage weak", 50) rescue nil
      end
      k = [(t - 0.3) / 0.3, 1.0].min
      @sprite.zoom_x = 1.0 + (0.5 * k)
      @sprite.zoom_y = 1.0 - (0.6 * k)
      @sprite.opacity = (255 * (1 - k)).round
      dispose if k >= 1.0
    else                                          # it went in: wobbles, then click or pop
      @sprite.y = ey + 6
      wob = 0.85
      if t < @shakes * wob
        n = (t % wob)
        frame(n < 0.1 ? 1 : n < 0.3 ? 2 : 0)
        return
      end
      t -= @shakes * wob
      if @outcome == "catch"
        v = -(110 * [t / 0.25, 1.0].min)
        @sprite.tone.set(v, v, v)
        @sprite.opacity = (255 * (1 - [(t - 0.6) / 0.4, 0].max)).round
      else
        unless @open
          @open = true
          frame(0)
        end
        @sprite.opacity = (255 * (1 - [t / 0.4, 1.0].min)).round
      end
      dispose if t > 1.0
    end
  end
end

module OutlawPeerBalls
  @balls = []

  def self.add(d)
    return unless $scene.is_a?(Scene_Map) && $PokemonSystem.show_online_players == 0
    vp = Spriteset_Map.viewport
    return unless vp
    @balls << OutlawPeerBall.new(d, vp)
  end

  def self.update
    return if @balls.empty?
    @balls.each(&:update)
    @balls.reject!(&:disposed?)
  end

  def self.clear
    @balls.each(&:dispose)
    @balls.clear
  end
end

NetworkClient.on("peer_throw") { |d| OutlawPeerBalls.add(d) }
EventHandlers.add(:on_frame_update, :outlaw_peer_balls, proc { OutlawPeerBalls.update })
EventHandlers.add(:on_enter_map, :outlaw_peer_balls, proc { |_old| OutlawPeerBalls.clear })
