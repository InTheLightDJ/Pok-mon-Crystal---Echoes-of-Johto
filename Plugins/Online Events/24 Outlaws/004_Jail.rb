#===============================================================================
# Jail: busted by a bounty hunter, or by a player who claimed your bounty
# (server: outlaw.js sends outlaw_jail { seconds, hunter, by, surrender }:
# 60 s + 1 s per $50 of bounty, at most 10 min, half if you came quietly)
#
# The jail map is JAIL_MAP (server: outlaw.js JAIL_MAP / NO_STEAL_MAPS). The
# sentence is saved with the game (quit inside and it carries on), Escape
# Ropes / Teleport / Dig just pull you back in (a jailbreak: more time and a
# bigger bounty), and at the end your Pokémon are healed and you're let out at
# the last Pokémon Center.
#===============================================================================
JAIL_MAP       = 515
JAIL_SPAWN     = [3, 2, 2]      # x, y, facing
JAIL_BREAK_ADD = 30             # seconds added for a jailbreak

class PokemonGlobalMetadata
  attr_accessor :outlaw_jail    # { "left" => seconds, "hunter" => key }
end

module OutlawJail
  @pending = nil
  @last = nil

  HUNTER_NAMES = { "jenny" => "Officer Jenny", "cynthia" => "Cynthia", "lance" => "Lance", "red" => "Red", "wes" => "Wes" }

  class << self
    def sentence; $PokemonGlobal&.outlaw_jail; end
    def active?; !sentence.nil? || !@pending.nil?; end
    def here?; $game_map && $game_map.map_id == JAIL_MAP; end

    def queue(d); @pending = d if d.is_a?(Hash); end
    def escaped!; @escaped = true; end

    def lock_up(d)
      secs = [d["seconds"].to_i, 1].max
      if sentence
        sentence["left"] = [sentence["left"], secs].max
        return
      end
      $PokemonGlobal.outlaw_jail = { "left" => secs.to_f, "hunter" => d["hunter"].to_s }
      unless d["resume"]
        who = d["by"] ? d["by"].to_s : (HUNTER_NAMES[d["hunter"].to_s] || "Officer Jenny")
        if d["surrender"]
          pbMessage(_INTL("You went quietly with {1}. They went easy on your sentence.", who))
        elsif d["by"]
          pbMessage(_INTL("{1} brought you in for your bounty! Off to jail!", who))
        else
          pbMessage(_INTL("{1} hauled you off to jail!", who))
        end
      end
      $game_screen.start_tone_change(Tone.new(-60, -60, -60, 40), 10)
      GhostPrison.transfer(JAIL_MAP, *JAIL_SPAWN)
      @intro = false
    end

    def release(early = false)
      $PokemonGlobal.outlaw_jail = nil
      @hud&.dispose
      @hud = nil
      $game_screen.start_tone_change(Tone.new(0, 0, 0, 0), 10)
      return unless here?
      pbMessage(early ? _INTL("Your sentence was cut short. You're free to go!") : _INTL("Time's up. You're free to go. Stay out of trouble!"))
      $player.heal_party
      GhostPrison.send_home
    end

    def tick
      now = System.uptime
      dt = @last ? [now - @last, 0.5].min : 0
      @last = now
      if @pending && GhostPrison.free?
        d = @pending
        @pending = nil
        lock_up(d)
        return
      end
      s = sentence
      unless s
        @hud&.dispose
        @hud = nil
        return
      end
      s["left"] -= dt
      if @escaped && !here? && GhostPrison.free?
        @escaped = false
        if s["left"] > 0
          s["left"] += JAIL_BREAK_ADD
          pbMessage(_INTL("Nice try! Back in your cell. That's another {1} seconds.", JAIL_BREAK_ADD))
          NetworkClient.send_msg({ action: "outlaw_crime", kind: "jailbreak" }) if Outlaw.online?
          GhostPrison.transfer(JAIL_MAP, *JAIL_SPAWN)
          return
        end
      end
      if here? && !@intro && GhostPrison.free?
        @intro = true
        pbMessage(_INTL("You're in jail. You'll be let out in {1} seconds.", s["left"].ceil))
      end
      update_hud
      release if s["left"] <= 0 && GhostPrison.free?
    end

    def update_hud
      unless sentence && here? && $scene.is_a?(Scene_Map)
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
      b.fill_rect(0, 0, 150, 24, Color.new(20, 20, 30, 190))
      pbDrawShadowText(b, 0, 4, 150, 20, _INTL("JAIL {1}:{2}", left / 60, format("%02d", left % 60)),
                       Color.new(255, 255, 255), Color.new(40, 40, 60), 1)
    end
  end
end

NetworkClient.on("outlaw_jail")   { |d| OutlawJail.queue(d) }
NetworkClient.on("outlaw_unjail") { |_d| OutlawJail.release(true) if OutlawJail.sentence }
EventHandlers.add(:on_frame_update, :outlaw_jail, proc { OutlawJail.tick })

# leaving any other way (Teleport, Dig, an Escape Rope...): pulled back in
EventHandlers.add(:on_enter_map, :outlaw_jail,
  proc { |_old_map_id| OutlawJail.escaped! if OutlawJail.sentence && !OutlawJail.here? }
)

# no saving in jail
if defined?(pbCanAutosave?)
  alias _outlaw_jail_pbCanAutosave? pbCanAutosave? unless defined?(_outlaw_jail_pbCanAutosave?)
  def pbCanAutosave?
    return false if OutlawJail.active?
    _outlaw_jail_pbCanAutosave?
  end
end
