#===============================================================================
# Ghost Prison (map 90; server: handlers/ghost_favors.js sends ghost_prison
# { who, seconds } when a demand isn't met, or an admin's GhostPrison.Name)
#
# PRISON_SECONDS on the prison's little plateau, then back where they were.
# While they're in:
#   - Darkrai and Haunter fly round the map at Blood Darkrai's haunting speed
#     (speed 4), now and then swooping past them (speed 5)
#   - a Mimikyu turns up somewhere near them, stands there staring for
#     MIMIKYU_STAY seconds, and is gone
#   - now and then Darkrai jumps at the screen: his picture (Graphics/Pokemon/
#     DARKRAI) small over them, zooming up big with a wiggle and his cry pitched
#     down, then floating away off the screen
#   - the headbutt tree (11,7) can be shaken without Headbutt: any Ghost type
#     that isn't legendary or mythical (built from the species data, so new
#     ones join by themselves)
# The sentence is saved with the game: quit inside and it carries on next time;
# and nobody's ever left on the map without one (sent back home).
#===============================================================================
GHOST_PRISON_MAP      = 90
GHOST_PRISON_SPAWN    = [8, 7, 6]      # x, y, facing (the plateau, the tree to the right)
GHOST_PRISON_TREE     = [11, 7]
GHOST_PRISON_SECONDS  = 120
GHOST_PRISON_FLY_SPEED   = 4           # Blood Darkrai haunting (125 ms a tile)
GHOST_PRISON_SWOOP_SPEED = 5           # his swoop (100 ms a tile)
GHOST_PRISON_MIMIKYU_EVERY = [18, 32]  # seconds between visits
GHOST_PRISON_MIMIKYU_STAY  = 10
GHOST_PRISON_SCARE_AT      = [25, 70]  # the jumpscare: this many seconds in...
GHOST_PRISON_SCARE_AGAIN   = 40        # ...and a % chance of a second one later

class PokemonGlobalMetadata
  attr_accessor :ghost_prison     # { "left" => seconds, "back" => [map, x, y, dir], "who" => "guy" | "girl" }
end

# a plain map character (the staring Mimikyu): Game_Character on its own lacks
# the event-trigger checks that turning and bumping call
class GhostPrisonCharacter < Game_Character
  def check_event_trigger_after_turning; end
  def check_event_trigger_touch(_dir); end
  def map_id; @map ? @map.map_id : $game_map.map_id; end
end

module GhostPrison
  @pending = nil
  @flyers  = []      # [[char, sprite, target, swoop_until]]
  @mimikyu = nil     # [char, sprite, gone_at]
  @next_mimikyu = 0
  @scares  = []
  @last    = nil

  class << self
    def sentence; $PokemonGlobal&.ghost_prison; end
    def active?; !sentence.nil?; end
    def here?; $game_map && $game_map.map_id == GHOST_PRISON_MAP; end

    def free?
      $scene.is_a?(Scene_Map) && !$game_temp.player_transferring && !$game_temp.in_battle &&
        !$game_temp.message_window_showing && !$game_temp.in_menu &&
        !$game_system.map_interpreter.running? && !$game_player.move_route_forcing
    end

    def ghost_name(who); who.to_s == "girl" ? _INTL("Ghost Girl") : _INTL("Ghost Guy"); end

    def queue(d); @pending = d if d.is_a?(Hash); end
    def escaped!; @escaped = true; end

    def transfer(map_id, x, y, dir = 2)
      $game_temp.player_new_map_id    = map_id
      $game_temp.player_new_x         = x
      $game_temp.player_new_y         = y
      $game_temp.player_new_direction = dir
      $game_temp.player_transferring  = true
    end

    def teleport_fx
      $game_player.animation_id = (GhostTrainer.teleport_anim_id rescue 16)
      pbSEPlay("Teleport") if FileTest.audio_exist?("Audio/SE/Teleport")
    end

    #---------------------------------------------------------------------------
    # In and out
    #---------------------------------------------------------------------------
    def lock_up(d)
      who = d["who"].to_s
      secs = [d["seconds"].to_i, 1].max
      if active?
        sentence["left"] = [sentence["left"], secs].max
        return
      end
      back = here? ? nil : [$game_map.map_id, $game_player.x, $game_player.y, $game_player.direction]
      $PokemonGlobal.ghost_prison = { "left" => secs.to_f, "back" => back, "who" => who }
      pbMessage(_INTL("{1}: Time's up. Off to GHOST PRISON with you!", ghost_name(who)))
      teleport_fx
      pbWait(0.6)
      $game_screen.start_tone_change(Tone.new(-120, -120, -80, 60), 10)
      transfer(GHOST_PRISON_MAP, *GHOST_PRISON_SPAWN)
      @scares = [rand(GHOST_PRISON_SCARE_AT[0]..GHOST_PRISON_SCARE_AT[1])]
      @scares << @scares[0] + rand(25..45) if rand(100) < GHOST_PRISON_SCARE_AGAIN
      @next_mimikyu = secs - rand(6..12)
      @shown_intro = false
    end

    def release
      s = sentence
      $PokemonGlobal.ghost_prison = nil
      clear_effects
      $game_screen.start_tone_change(Tone.new(0, 0, 0, 0), 10)
      return unless here?
      pbMessage(_INTL("{1}: Okay, okay. You can go. Behave yourself this time.", ghost_name(s && s["who"])))
      teleport_fx
      pbWait(0.6)
      back = s && s["back"]
      if back && back[0] != GHOST_PRISON_MAP
        transfer(back[0], back[1], back[2], back[3] || 2)
      else
        send_home
      end
    end

    # nowhere to go back to: the last Pokémon Center (or the start)
    def send_home
      $PokemonGlobal.ghost_prison = nil
      if $PokemonGlobal.pokecenterMapId && $PokemonGlobal.pokecenterMapId >= 0
        transfer($PokemonGlobal.pokecenterMapId, $PokemonGlobal.pokecenterX, $PokemonGlobal.pokecenterY, $PokemonGlobal.pokecenterDirection || 2)
      else
        home = GameData::PlayerMetadata.get($player.character_ID)&.home || GameData::Metadata.get.home
        transfer(home[0], home[1], home[2], home[3] || 2) if home
      end
    rescue StandardError => e
      echoln("[GhostPrison] send_home: #{e.message}") if $DEBUG
    end

    #---------------------------------------------------------------------------
    # Every frame
    #---------------------------------------------------------------------------
    def tick
      now = System.uptime
      dt = @last ? [now - @last, 0.5].min : 0
      @last = now
      if @pending && free?
        d = @pending
        @pending = nil
        lock_up(d)
        return
      end
      unless active?
        clear_effects
        # never stuck in the prison without a sentence (an old save, a crash...)
        # (the Outlaws' jail uses this map for now: Plugins/Online Events/24 Outlaws/004_Jail.rb)
        if here? && free? && !(defined?(OutlawJail) && OutlawJail.active?)
          send_home
        end
        return
      end
      sentence["left"] -= dt
      if @escaped && !here? && free?
        @escaped = false
        if sentence["left"] > 0
          pbMessage(_INTL("{1}: Nice try! Back you go.", ghost_name(sentence["who"])))
          transfer(GHOST_PRISON_MAP, *GHOST_PRISON_SPAWN)
          return
        end
      end
      if here? && $scene.is_a?(Scene_Map)
        intro if !@shown_intro && free?
        effects(dt)
      end
      update_hud
      release if sentence && sentence["left"] <= 0 && free?
    end

    def intro
      @shown_intro = true
      pbMessage(_INTL("...the air is freezing. Something is watching you from the dark."))
      pbMessage(_INTL("You'll be let out in {1} seconds. Try to keep calm.", sentence["left"].ceil))
    end

    #---------------------------------------------------------------------------
    # The flyers, Mimikyu, the jumpscare
    #---------------------------------------------------------------------------
    def effects(_dt)
      vp = Spriteset_Map.viewport
      return unless vp
      if @flyers.empty?
        [[:DARKRAI, "Followers/DARKRAI"], [:HAUNTER, "Followers/HAUNTER"]].each do |sp, cs|
          next unless pbResolveBitmap("Graphics/Characters/#{cs}")
          c = ShadowLugiaCharacter.new($game_map, sp, cs)
          c.moveto(rand($game_map.width), rand($game_map.height))
          c.move_speed = GHOST_PRISON_FLY_SPEED
          @flyers << [c, Sprite_Character.new(vp, c), nil, 0]
        end
      end
      @flyers.each { |f| fly(f) }
      mimikyu_tick(vp)
      left = sentence["left"]
      elapsed = GHOST_PRISON_SECONDS - left
      if @scares.any? && elapsed >= @scares[0] && free?
        @scares.shift
        jumpscare
      end
    end

    def fly(f)
      c, s = f[0], f[1]
      unless c.moving?
        # now and then a swoop right past them; otherwise anywhere on the map
        if !f[2] || (c.x == f[2][0] && c.y == f[2][1])
          if rand(100) < 25
            px, py = $game_player.x, $game_player.y
            f[2] = [(px + [-2, -1, 1, 2].sample).clamp(0, $game_map.width - 1), (py + [-2, -1, 1, 2].sample).clamp(0, $game_map.height - 1)]
            f[3] = System.uptime + 3
          else
            f[2] = [rand($game_map.width), rand($game_map.height)]
          end
        end
        c.move_speed = System.uptime < f[3] ? GHOST_PRISON_SWOOP_SPEED : GHOST_PRISON_FLY_SPEED
        tx, ty = f[2]
        dx = (tx <=> c.x)
        dy = (ty <=> c.y)
        if dx != 0 && (dy == 0 || rand(2) == 0)
          c.fly_to(c.x + dx, c.y, dx > 0 ? 6 : 4)
        elsif dy != 0
          c.fly_to(c.x, c.y + dy, dy > 0 ? 2 : 8)
        end
      end
      c.update
      s.update
      s.z = 100_000
      s.opacity = 210
    end

    def mimikyu_tick(vp)
      left = sentence["left"]
      if @mimikyu
        c, s, gone = @mimikyu
        c.turn_toward_player
        c.update
        s.update
        if left <= gone
          s.opacity -= 12
          if s.opacity <= 0
            s.dispose
            @mimikyu = nil
            @next_mimikyu = left - rand(GHOST_PRISON_MIMIKYU_EVERY[0]..GHOST_PRISON_MIMIKYU_EVERY[1])
          end
        end
        return
      end
      return if left > @next_mimikyu || !pbResolveBitmap("Graphics/Characters/Followers/MIMIKYU")
      spot = mimikyu_spot
      return @next_mimikyu = left - 5 unless spot
      c = GhostPrisonCharacter.new($game_map)
      c.character_name = "Followers/MIMIKYU"
      c.moveto(*spot)
      c.turn_toward_player
      s = Sprite_Character.new(vp, c)
      @mimikyu = [c, s, left - GHOST_PRISON_MIMIKYU_STAY]
      GameData::Species.play_cry_from_species(:MIMIKYU, 0, 40, 70) rescue nil
    end

    # a walkable tile 3-6 away from them, not on them
    def mimikyu_spot
      px, py = $game_player.x, $game_player.y
      30.times do
        x = px + rand(-6..6)
        y = py + rand(-6..6)
        d = (x - px).abs + (y - py).abs
        next unless d.between?(3, 6) && $game_map.valid?(x, y) && $game_map.passable?(x, y, 0)
        return [x, y]
      end
      nil
    end

    def jumpscare
      bmp = pbResolveBitmap("Graphics/Pokemon/DARKRAI")
      return unless bmp
      vp = Viewport.new(0, 0, Graphics.width, Graphics.height)
      vp.z = 200_000
      spr = Sprite.new(vp)
      spr.bitmap = Bitmap.new(bmp)
      fw = spr.bitmap.height    # front sprites can be a strip of square frames
      spr.src_rect.set(0, 0, [fw, spr.bitmap.width].min, fw)
      spr.ox = spr.src_rect.width / 2
      spr.oy = fw / 2
      sx = $game_player.screen_x
      sy = $game_player.screen_y - 16
      dark = Sprite.new(vp)
      dark.bitmap = Bitmap.new(Graphics.width, Graphics.height)
      dark.bitmap.fill_rect(0, 0, Graphics.width, Graphics.height, Color.new(0, 0, 0))
      dark.opacity = 0
      dark.z = -1
      GameData::Species.play_cry_from_species(:DARKRAI, 0, 100, 55) rescue nil
      $game_screen.start_shake(6, 9, 30) rescue nil
      t0 = System.uptime
      loop do
        t = System.uptime - t0
        if t < 0.7                          # zoom in, wiggling
          k = t / 0.7
          z = 0.15 + (2.6 * k * k)
          spr.zoom_x = spr.zoom_y = z
          spr.angle = Math.sin(t * 40) * 12 * (1 - k * 0.5)
          spr.x = sx + (Graphics.width / 2 - sx) * k + Math.sin(t * 55) * 6
          spr.y = sy + (Graphics.height / 2 - sy) * k + Math.cos(t * 47) * 4
          dark.opacity = (150 * k).to_i
        elsif t < 1.1                       # in their face
          spr.angle = Math.sin(t * 60) * 5
          spr.x = Graphics.width / 2 + Math.sin(t * 70) * 4
        elsif t < 1.8                       # floats away, off the top right
          k = (t - 1.1) / 0.7
          spr.x = Graphics.width / 2 + (Graphics.width * 0.9) * k
          spr.y = Graphics.height / 2 - (Graphics.height * 0.9) * k
          spr.zoom_x = spr.zoom_y = 2.75 - k
          spr.angle = 20 * k
          dark.opacity = (150 * (1 - k)).to_i
        else
          break
        end
        Graphics.update
        Input.update
        $scene.spriteset&.update rescue nil
      end
    ensure
      spr&.bitmap&.dispose
      spr&.dispose
      dark&.bitmap&.dispose
      dark&.dispose
      vp&.dispose
    end

    #---------------------------------------------------------------------------
    # The time left, top-left
    #---------------------------------------------------------------------------
    def update_hud
      show = active? && here? && $scene.is_a?(Scene_Map)
      unless show
        @hud&.dispose
        @hud = nil
        return
      end
      left = [sentence["left"].ceil, 0].max
      if !@hud || @hud.disposed?
        @hud = BitmapSprite.new(150, 24, nil)
        @hud.z = 99_999
        @hud.x = 4
        @hud.y = 4
        pbSetSmallFont(@hud.bitmap)
        @hud_left = nil
      end
      return if @hud_left == left
      @hud_left = left
      b = @hud.bitmap
      b.clear
      b.fill_rect(0, 0, 150, 24, Color.new(10, 0, 20, 180))
      pbDrawShadowText(b, 0, 4, 150, 20, _INTL("GHOST PRISON {1}:{2}", left / 60, format("%02d", left % 60)),
                       Color.new(230, 210, 255), Color.new(30, 0, 40), 1)
    end

    def clear_effects
      @flyers.each { |f| f[1].dispose unless f[1].disposed? }
      @flyers.clear
      if @mimikyu
        @mimikyu[1].dispose unless @mimikyu[1].disposed?
        @mimikyu = nil
      end
      @hud&.dispose
      @hud = nil
    end

    #---------------------------------------------------------------------------
    # The tree: any Ghost type that isn't legendary / mythical
    #---------------------------------------------------------------------------
    def tree_species
      @tree ||= begin
        list = []
        GameData::Species.each_species do |sp|
          next unless sp.types.include?(:GHOST)
          next if sp.has_flag?("Legendary") || sp.has_flag?("Mythical") || sp.has_flag?("UltraBeast")
          next if sp.id.to_s.start_with?("BLOOD", "SHADOW")
          next unless pbResolveBitmap("Graphics/Pokemon/#{sp.species}")
          prev = sp.get_previous_species
          w = if prev == sp.species then 6          # unevolved: common
              elsif sp.get_evolutions(true).any? then 3
              else 1                                 # fully evolved: rare
              end
          list << [sp.species, w]
        end
        list
      end
    end

    def shake_tree
      pbSEPlay("Headbutt") rescue nil
      pbMessage(_INTL("You shook the tree as hard as you could..."))
      list = tree_species
      if list.empty? || rand(100) >= 70
        pbMessage(_INTL("...something giggled in the branches. Nothing came out."))
        return true
      end
      total = list.sum { |x| x[1] }
      r = rand(total)
      sp = list.find { |x| (r -= x[1]) < 0 }&.first || list[0][0]
      lv = (12 + ($player.badge_count * 5) + rand(-3..3)).clamp(5, 70)
      WildBattle.start(sp, lv)
      true
    end
  end
end

NetworkClient.on("ghost_prison") { |d| GhostPrison.queue(d) }
EventHandlers.add(:on_frame_update, :ghost_prison, proc { GhostPrison.tick })

# leaving the prison any other way (Teleport, Dig, an Escape Rope...): pulled back in
EventHandlers.add(:on_enter_map, :ghost_prison,
  proc { |_old_map_id|
    GhostPrison.clear_effects
    GhostPrison.escaped! if GhostPrison.active? && !GhostPrison.here?
  }
)

# the headbutt tree, no Headbutt needed
alias _ghost_prison_pbHeadbutt pbHeadbutt unless defined?(_ghost_prison_pbHeadbutt)
def pbHeadbutt(event = nil)
  return GhostPrison.shake_tree if GhostPrison.here?
  _ghost_prison_pbHeadbutt(event)
end

# no saving in the prison (the sentence would still carry on, but no)
if defined?(pbCanAutosave?)
  alias _ghost_prison_pbCanAutosave? pbCanAutosave? unless defined?(_ghost_prison_pbCanAutosave?)
  def pbCanAutosave?
    return false if GhostPrison.active?
    _ghost_prison_pbCanAutosave?
  end
end
