#===============================================================================
# Shade: the thief ghost (all in this game: nothing goes to the server, and he
# never says a word in the chat; the Ghost Guy and Ghost Girl tell stories
# about him: server handlers/ghost_helper.js tellShade)
#
# Rarely (SHADE_ODDS a route / town walked into; much likelier in October,
# likelier still on Halloween) he turns up a few tiles from you, says something
# about one of your cheap items (SHADE_MAX_PRICE or less) over his head,
# pinches it (a text box says so, for anyone who wasn't looking) and runs.
# He runs a little slower than you do, but he dodges: catch him (walk into
# him) within SHADE_RUN_SECONDS and you get it back, one more of it, and some
# money he was carrying. Too slow: he's gone, and so is your item.
#===============================================================================
SHADE_NAME        = "Shade"
SHADE_CHARSET     = "trainer_SHADE"      # the Ghost Guy's sprite, in green with red eyes
SHADE_ODDS        = 400                  # 1 in this, a map entered
SHADE_ODDS_OCT    = 45                   # October
SHADE_ODDS_HALLOWEEN = 12                # October 31
SHADE_DEBUG_ODDS  = nil                  # testing: a number = 1 in this when run in debug ($DEBUG); nil = normal odds (keep nil for releases)
SHADE_MAX_PRICE   = 500
SHADE_RUN_SECONDS = 40
SHADE_SPEED       = 3                    # walking pace (you run at 4); he pauses to taunt
SHADE_NO_MAPS     = [90, 280, 281, 282, 283, 508, 510]   # Ghost Prison, the Battle Tower, the New Dimension, Ghost Town

class ShadeCharacter < Game_Character
  def initialize(map)
    super(map)
    @character_name = SHADE_CHARSET
    @walk_anime = true
    @step_anime = false
    self.move_speed = SHADE_SPEED
  end

  def name; "Shade"; end
  def triggerLeaveTile; end
  # only Game_Event / Game_Player have these; turning or bumping calls them
  def check_event_trigger_after_turning; end
  def check_event_trigger_touch(_dir); end
  # the step handlers (grass rustle, puddles...) ask which map he's on
  def map_id; @map ? @map.map_id : $game_map.map_id; end
end

module Shade
  @char   = nil
  @sprite = nil
  @state  = nil    # :appear, :steal, :run, :caught, :escape
  @item   = nil
  @until  = 0
  @due    = nil    # uptime he shows up (a few seconds after walking in)

  STEAL_LINES = ["Ooh, what's this? A {1}!", "Ooh, shiny! Is that a {1}?", "A {1}? Don't mind if I do~",
                 "Nice {1} you got there...", "Hey! Is that a {1}? For me?!"]
  TAKE_LINES  = ["Mine now! Hehehe!", "Thanks~! Bye!", "Finders keepers!", "You snooze, you lose!"]
  TAUNT_LINES = ["Too slow!", "Catch me if you can!", "Nyah nyah~", "Over here!", "Hehehe!", "Is that all you've got?",
                 "Ghost Guy's faster than you!", "So close!"]
  CAUGHT_LINES = ["Okay, okay! Here!", "Aw, no fair!", "Fine! Take it back!", "You're fast... for a living person."]
  ESCAPE_LINES = ["Hehe~ too slow! Bye bye!", "Thanks for the {1}!", "See ya, sucker!"]

  class << self
    def active?; !@state.nil?; end

    def odds
      return SHADE_DEBUG_ODDS if $DEBUG && SHADE_DEBUG_ODDS
      t = Time.now
      return SHADE_ODDS_HALLOWEEN if t.month == 10 && t.day == 31
      return SHADE_ODDS_OCT if t.month == 10
      SHADE_ODDS
    end

    def outdoor?
      GameData::MapMetadata.try_get($game_map.map_id)&.outdoor_map rescue false
    end

    # a cheap item from the bag (not key items / machines / mail)
    def steal_pick
      list = []
      $bag.pockets.each do |pocket|
        (pocket || []).each do |slot|
          it = GameData::Item.try_get(slot[0])
          next unless it && slot[1].to_i > 0
          next if it.is_important? || it.is_key_item? || it.is_machine? || it.is_mail?
          next unless it.price.to_i > 0 && it.price.to_i <= SHADE_MAX_PRICE
          list << it.id
        end
      end
      list.sample
    rescue StandardError
      nil
    end

    def entered_map
      dispose
      @due = nil
      return if SHADE_NO_MAPS.include?($game_map.map_id) || !outdoor?
      return if defined?(GhostPrison) && GhostPrison.active?
      return unless rand(odds) == 0
      @due = System.uptime + rand(3.0..8.0)
    end

    def free?
      $scene.is_a?(Scene_Map) && !$game_temp.player_transferring && !$game_temp.in_battle &&
        !$game_temp.message_window_showing && !$game_temp.in_menu &&
        !$game_system.map_interpreter.running? && !$game_player.move_route_forcing
    end

    def say(text)
      PlayerBubbles.say(@char, text) if defined?(PlayerBubbles) && @char
    end

    def poof
      return unless @char
      @char.animation_id = (GhostTrainer.teleport_anim_id rescue 16)
      pbSEPlay("Teleport", 70) if FileTest.audio_exist?("Audio/SE/Teleport")
    end

    # a walkable tile 2-4 from the player
    def spot_near
      px, py = $game_player.x, $game_player.y
      40.times do
        x = px + rand(-4..4)
        y = py + rand(-4..4)
        d = (x - px).abs + (y - py).abs
        next unless d.between?(2, 4) && $game_map.valid?(x, y) && $game_map.passable?(x, y, 0)
        next if $game_map.events.values.any? { |e| e.x == x && e.y == y && !e.through }
        return [x, y]
      end
      nil
    end

    def appear
      @due = nil
      @item = steal_pick
      return unless @item
      spot = spot_near
      return unless spot
      vp = Spriteset_Map.viewport
      return unless vp
      @char = ShadeCharacter.new($game_map)
      @char.moveto(*spot)
      @char.turn_toward_player
      @sprite = Sprite_Character.new(vp, @char)
      poof
      @state = :appear
      @until = System.uptime + 1.2
      say(_INTL(STEAL_LINES.sample, GameData::Item.get(@item).name))
    end

    def steal
      name = GameData::Item.get(@item).name
      $bag.remove(@item, 1)
      say(TAKE_LINES.sample)
      pbSEPlay("GUI sel buzzer") rescue nil
      pbMessage(_INTL("A ghost called {1} snatched your {2}!\nCatch him before he gets away!", SHADE_NAME, name))
      @state = :run
      @until = System.uptime + SHADE_RUN_SECONDS
      @next_taunt = System.uptime + rand(3.0..6.0)
    end

    def run_step
      return if @char.moving?
      # stop and taunt now and then: that's when you catch him
      if System.uptime >= @next_taunt
        @next_taunt = System.uptime + rand(4.0..7.0)
        @pause_until = System.uptime + rand(0.6..1.2)
        @char.turn_toward_player
        say(TAUNT_LINES.sample)
      end
      return if @pause_until && System.uptime < @pause_until
      px, py = $game_player.x, $game_player.y
      best = nil
      [2, 4, 6, 8].shuffle.each do |dir|
        next unless @char.passable?(@char.x, @char.y, dir)
        nx = @char.x + (dir == 6 ? 1 : dir == 4 ? -1 : 0)
        ny = @char.y + (dir == 2 ? 1 : dir == 8 ? -1 : 0)
        d = (nx - px).abs + (ny - py).abs + rand * 1.5
        best = [dir, d] if !best || d > best[1]
      end
      return unless best
      case best[0]
      when 2 then @char.move_down
      when 4 then @char.move_left
      when 6 then @char.move_right
      when 8 then @char.move_up
      end
    end

    def touching?
      return false unless @char
      (@char.x - $game_player.x).abs + (@char.y - $game_player.y).abs <= 1 &&
        ((@char.x == $game_player.x && @char.y == $game_player.y) ||
         ($game_player.x + ($game_player.direction == 6 ? 1 : $game_player.direction == 4 ? -1 : 0) == @char.x &&
          $game_player.y + ($game_player.direction == 2 ? 1 : $game_player.direction == 8 ? -1 : 0) == @char.y))
    end

    def caught
      @state = :caught
      @char.turn_toward_player
      say(CAUGHT_LINES.sample)
      money = rand(200..600)
      pbMessage(_INTL("You caught {1}!", SHADE_NAME))
      pbReceiveItem(@item, 2) || pbMessage(_INTL("...but your Bag's full. He kept it."))
      $player.money += money
      pbMessage(_INTL("{1} dropped ${2} while fleeing!", SHADE_NAME, money.to_s_formatted))
      poof
      @until = System.uptime + 0.6
      @state = :escape_done
    end

    def got_away
      name = GameData::Item.get(@item).name
      @char.turn_toward_player
      say(_INTL(ESCAPE_LINES.sample, name))
      poof
      @state = :escape_done
      @until = System.uptime + 1.0
      @lost = name
    end

    def update
      unless $scene.is_a?(Scene_Map)
        return
      end
      appear if @due && System.uptime >= @due && !active? && free?
      return unless active? && @char
      @char.update
      @sprite.update
      case @state
      when :appear
        steal if System.uptime >= @until && free?
      when :run
        if touching? && free?
          caught
        elsif System.uptime >= @until && free?
          got_away
        elsif free?
          run_step
        end
      when :escape_done
        if System.uptime >= @until
          lost = @lost
          dispose
          pbMessage(_INTL("{1} got away with your {2}...", SHADE_NAME, lost)) if lost && free?
        end
      end
    end

    def dispose
      @sprite&.dispose unless @sprite&.disposed?
      @sprite = nil
      @char = nil
      @state = nil
      @lost = nil
    end

    # testing (debug console): Shade.now
    def now
      @due = System.uptime
    end
  end
end

EventHandlers.add(:on_enter_map, :shade, proc { |_old| Shade.entered_map })
EventHandlers.add(:on_frame_update, :shade, proc { Shade.update })
