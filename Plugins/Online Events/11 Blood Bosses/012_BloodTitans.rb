#===============================================================================
# Blood Groudon, Blood Kyogre and Blood Rayquaza (server: handlers/blood_titans.js)
#
# Only players with switch 117 on see them, hear of them in chat and get
# their weather and scars (the game tells the server, like switch 116 and
# Blood Mewtwo). They roam the routes and towns (011_BloodRotomHoOh.rb's
# BloodWanderer). Standing on the same tile starts the battle.
#
# Blood Groudon only wakes when an event wakes him (gone, he stays gone until
# the next one):   Script: pbSpawnBloodGroudon        (wherever he'd wake)
#               Script: pbSpawnBloodGroudon(true)  (next to the player; on a
#                                                   route or town only)
# Only for a player with switch 117 on, and not while he's awake; true if he
# woke, false if not (offline, switch off, awake, not outside); no message.
#
# Walking Route 41 or Route 21 he wakes Blood Kyogre. The two hunt each other
# and fight when they share a map; a fight in Old Bark Town, Mt. Silver,
# Saffron or Goldenrod may wake Blood Rayquaza (so may Blood Deoxys entering
# Goldenrod). Rayquaza kills every blood boss he finds, and sleeps once
# they're all gone (the server does all that).
#
# Weather on their map: sun (Groudon), rain (Kyogre), fog (both).
# Scars: every tile Groudon crosses turns to land (tile 3 or 6 of the Johto /
# Kanto tileset), every tile Kyogre crosses to water (the sea autotile), on the
# bottom layer, for this game only, while either of them is awake.
#
# The battles: each weakness hit takes 1/10 of its HP (001_BloodMewtwo.rb):
#   Groudon:  only the moves of a Kyogre (any: normal, Shadow, Blood) or a Blood Rayquaza
#   Kyogre:   only the moves of a Groudon (any) or a Blood Rayquaza
#   Rayquaza: only the moves of a Blood Deoxys
#===============================================================================
BLOOD_TITAN_SWITCH     = 117
BLOOD_TITAN_MOVE_SPEED = 3            # 0.25 s a tile: must match MS_PER_TILE (250) in blood_titans.js
BLOOD_GROUDON_MOVES    = [:PRECIPICEBLADES, :ERUPTION, :EARTHQUAKE, :BULKUP]
BLOOD_KYOGRE_MOVES     = [:ORIGINPULSE, :WATERSPOUT, :THUNDER, :ICEBEAM]
BLOOD_RAYQUAZA_MOVES   = [:DRAGONASCENT, :EXTREMESPEED, :OUTRAGE, :DRAGONDANCE]
BLOOD_SCAR_TILESETS    = [1, 3, 4]    # Johto, Johto nite, Kanto
BLOOD_SCAR_LAND        = [386, 389]   # the tileset's 3rd and 6th tiles (grass, path)
BLOOD_SCAR_WATER       = 144          # the 4th autotile slot (the sea), its middle tile

module BloodTitans
  @unlock_sent = false

  def self.unlocked?; $game_switches && $game_switches[BLOOD_TITAN_SWITCH] ? true : false; end
  def self.online?; BloodMewtwo.online?; end

  # tells the server this game can see them (once per login)
  def self.report_unlock
    return if @unlock_sent || !unlocked? || !online?
    @unlock_sent = true
    NetworkClient.send_msg({ action: "blood_titans_unlock" })
  end

  def self.logged_in; @unlock_sent = false; end
end

#===============================================================================
# The battles
#===============================================================================
class Battle::BloodGroudonEncounter < Battle::BloodMewtwoEncounter
  def net; "blood_groudon"; end
  def weaknesses; [:user_species]; end
  def weak_species; [:KYOGRE, :BLOODKYOGRE, :BLOODRAYQUAZA]; end
  def defeat_text(by); _INTL("{1} drowned {2}!", by, @boss_name); end
  def elsewhere_text; _INTL("The sea has struck {1} elsewhere too!", @boss_name); end
end

class Battle::BloodKyogreEncounter < Battle::BloodMewtwoEncounter
  def net; "blood_kyogre"; end
  def weaknesses; [:user_species]; end
  def weak_species; [:GROUDON, :BLOODGROUDON, :BLOODRAYQUAZA]; end
  def defeat_text(by); _INTL("{1} buried {2}!", by, @boss_name); end
  def elsewhere_text; _INTL("The land has struck {1} elsewhere too!", @boss_name); end
end

class Battle::BloodRayquazaEncounter < Battle::BloodMewtwoEncounter
  def net; "blood_rayquaza"; end
  def weaknesses; [:user_species]; end
  def weak_species; [:BLOODDEOXYS]; end
  def defeat_text(by); _INTL("{1} brought {2} out of the sky!", by, @boss_name); end
  def elsewhere_text; _INTL("Blood Deoxys has wounded {1} elsewhere too!", @boss_name); end
end

titan_gate = proc { BloodTitans.unlocked? }
BloodGroudon  = BloodWanderer.new("blood_groudon", :BLOODGROUDON, "Blood Groudon", BLOOD_GROUDON_MOVES,
                                  BLOOD_TITAN_MOVE_SPEED, ["Followers/BLOODGROUDON", "BLOODGROUDON", "Followers/GROUDON"],
                                  Battle::BloodGroudonEncounter, titan_gate)
BloodKyogre   = BloodWanderer.new("blood_kyogre", :BLOODKYOGRE, "Blood Kyogre", BLOOD_KYOGRE_MOVES,
                                  BLOOD_TITAN_MOVE_SPEED, ["Followers/BLOODKYOGRE", "Followers/KYOGRE"],
                                  Battle::BloodKyogreEncounter, titan_gate)
BloodRayquaza = BloodWanderer.new("blood_rayquaza", :BLOODRAYQUAZA, "Blood Rayquaza", BLOOD_RAYQUAZA_MOVES,
                                  BLOOD_TITAN_MOVE_SPEED, ["Followers/BLOODRAYQUAZA", "Followers/RAYQUAZA"],
                                  Battle::BloodRayquazaEncounter, titan_gate)

#===============================================================================
# Weather on their map: sun / rain / fog (both). The map's own comes back when
# they leave it; a new map sets its own anyway (Overworld's :set_weather).
#===============================================================================
module BloodTitanWeather
  @saved = nil   # [type, power] before theirs

  def self.wanted
    return nil unless BloodTitans.unlocked? && BloodTitans.online? && $scene.is_a?(Scene_Map)
    g = BloodGroudon.here?
    k = BloodKyogre.here?
    return :Fog if g && k
    return :Sun if g
    return :Rain if k
    nil
  end

  def self.tick
    return unless $game_screen
    want = wanted
    if want
      @saved ||= [$game_screen.weather_type,
                  [($game_screen.weather_max.to_i * 10 / RPG::Weather::MAX_SPRITES) - 1, 0].max]
      $game_screen.weather(want, 9, 20) if $game_screen.weather_type != want
    elsif @saved
      type, power = @saved
      @saved = nil
      $game_screen.weather(type, power, 20)
    end
  end

  def self.entered_map; @saved = nil; end
end

#===============================================================================
# Scars: land where Groudon walked, water where Kyogre swam
#===============================================================================
module BloodScars
  @scars = {}   # map id => { [x, y] => "L" / "W" } (the server's: finished stretches)

  def self.receive(d)
    @scars = {} if d["reset"]
    (d["maps"] || {}).each do |id, list|
      h = {}
      list.each { |x, y, k| h[[x.to_i, y.to_i]] = k.to_s }
      @scars[id.to_i] = h
    end
  end

  # the tiles `ms` into a plan has crossed (as blood_titans.js walkedTiles)
  def self.walked(path, ms_per_tile, ms)
    out = []
    t = ms
    path.each_with_index do |(x, y, wait), i|
      break if t < 0
      out << [x, y] if i == 0
      t -= wait
      q = path[i + 1]
      break if !q || t < 0
      dx = q[0] - x
      dy = q[1] - y
      steps = dx.abs + dy.abs
      done = [steps, (t / ms_per_tile).floor].min
      (1..done).each do |s|
        sx = [s, dx.abs].min
        out << [x + (dx <=> 0) * sx, y + (dy <=> 0) * (s - sx)]
      end
      break if done < steps
      t -= steps * ms_per_tile
    end
    out
  end

  # this map's scars now: the server's, and the stretch each one is walking
  def self.wanted(map_id)
    want = (@scars[map_id] || {}).dup
    [[BloodGroudon, "L"], [BloodKyogre, "W"]].each do |w, kind|
      st = w.state
      next unless st && st[:map_id] == map_id
      ms = ((System.unscaled_uptime - st[:started]) * 1000).to_i
      walked(st[:path], st[:ms_per_tile], ms).each { |xy| want[xy] = kind }
    end
    want
  end

  def self.loaded_maps
    maps = $map_factory ? $map_factory.maps.compact : []
    maps << $game_map if $game_map && !maps.include?($game_map)
    maps
  end

  # { [x, y] => [kind, the 3 original tiles] } put on this map
  def self.done(map)
    map.instance_variable_get(:@blood_scars) || map.instance_variable_set(:@blood_scars, {})
  end

  def self.tick
    return unless Graphics.frame_count % 10 == 0
    on = BloodTitans.unlocked? && BloodTitans.online?
    loaded_maps.each { |map| on ? apply(map) : restore(map) }
  end

  def self.apply(map)
    return unless BLOOD_SCAR_TILESETS.include?(map.tileset_id)
    data = map.data
    want = wanted(map.map_id)
    put = done(map)
    put.keys.each do |xy|
      next if want[xy]
      _kind, orig = put.delete(xy)
      data[xy[0], xy[1], 0] = orig
    end
    want.each do |(x, y), kind|
      next if put[[x, y]] && put[[x, y]][0] == kind
      next if x < 0 || y < 0 || x >= map.width || y >= map.height
      # not under the player's feet (later, once they've stepped off)
      next if map == $game_map && $game_player && $game_player.x == x && $game_player.y == y
      orig = put[[x, y]] ? put[[x, y]][1] : data[x, y, 0]
      data[x, y, 0] = kind == "L" ? BLOOD_SCAR_LAND[(x * 7 + y * 13) % 2] : BLOOD_SCAR_WATER
      put[[x, y]] = [kind, orig]
    end
  end

  def self.restore(map)
    put = map.instance_variable_get(:@blood_scars)
    return if !put || put.empty?
    put.each { |(x, y), (_kind, orig)| map.data[x, y, 0] = orig }
    put.clear
  end
end

#===============================================================================
# Event command: wake Blood Groudon now (see the top of this file)
#===============================================================================
def pbSpawnBloodGroudon(here = false)
  return false unless BloodTitans.unlocked? && BloodTitans.online?
  BloodTitans.report_unlock
  result = nil
  cb = NetworkClient.on("blood_groudon_force_result") { |d| result = d }
  NetworkClient.send_msg({ action: "blood_groudon_force", here: here ? true : false })
  120.times { Graphics.update; Input.update; NetworkClient.update; break if result }
  NetworkClient.remove("blood_groudon_force_result", cb)
  result ? result["ok"] == true : false
rescue StandardError
  false
end

#===============================================================================
# Server messages and hooks
#===============================================================================
NetworkClient.on("login_ok") { |_d| BloodTitans.logged_in }
NetworkClient.on("blood_scars") { |d| BloodScars.receive(d) }

EventHandlers.add(:on_enter_map, :blood_titans, proc { |_old_map_id|
  BloodGroudon.destroy_sprite
  BloodKyogre.destroy_sprite
  BloodRayquaza.destroy_sprite
  BloodTitanWeather.entered_map
})
EventHandlers.add(:on_frame_update, :blood_titans, proc {
  BloodTitans.report_unlock if Graphics.frame_count % 60 == 0
  BloodGroudon.tick
  BloodKyogre.tick
  BloodRayquaza.tick
  BloodTitanWeather.tick
  BloodScars.tick
})
