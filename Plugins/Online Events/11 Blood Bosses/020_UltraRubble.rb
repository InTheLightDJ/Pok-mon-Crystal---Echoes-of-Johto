#===============================================================================
# The Ultra Beasts' rubble (server: ultra_beasts.js; houses: ultra_houses.json)
#
# A fight next to a house turns it to rocks for everyone: the overworld
# tileset's 3x3 cliff piece (ULTRA_RUBBLE_CORNER is its top-left tile; the
# middle one fills, the edges and corners go round the outside), with a cave
# mouth (ULTRA_RUBBLE_DOOR) on the door so the house can still be gone into.
# It stays until the Ghost Guy rebuilds it, 3x3 at a time. Only the bottom
# layer changes (and the building bits on the two above it are hidden), for
# this game only; the map's own tiles come back when it's mended.
# Stakataka's walls (ultra_walls) are drawn the same way, while they last.
#===============================================================================
ULTRA_RUBBLE_TILESETS = [1, 2, 3, 4, 5, 6]   # Johto / Kanto overworld (day, morning, nite)
ULTRA_RUBBLE_CORNER   = 402                  # 3 down, 3 across: the cliff piece's top-left
ULTRA_RUBBLE_DOOR     = 406                  # the cave mouth
ULTRA_RUBBLE_FROM     = 424                  # building tiles on the upper layers (hidden too)

module UltraRubble
  @rubble = {}   # map id => { [x, y] => door? }
  @walls  = {}   # map id => { [x, y] => false } (Stakataka's, for a while: ultra_walls)

  def self.receive(d)
    @rubble = {} if d["reset"]
    (d["maps"] || {}).each do |id, list|
      h = {}
      (list || []).each { |x, y, door| h[[x.to_i, y.to_i]] = door.to_i == 1 }
      if h.empty? then @rubble.delete(id.to_i) else @rubble[id.to_i] = h end
    end
  end

  def self.receive_walls(d)
    @walls = {}
    (d["maps"] || {}).each do |id, list|
      h = {}
      (list || []).each { |x, y| h[[x.to_i, y.to_i]] = false }
      @walls[id.to_i] = h unless h.empty?
    end
  end

  def self.loaded_maps
    maps = $map_factory ? $map_factory.maps.compact : []
    maps << $game_map if $game_map && !maps.include?($game_map)
    maps
  end

  # { [x, y] => [tile put, [the 3 original tiles]] } on this map
  def self.done(map)
    map.instance_variable_get(:@ultra_rubble) || map.instance_variable_set(:@ultra_rubble, {})
  end

  # the cliff piece for (x, y): its place in the 3x3 by which neighbours are rocks too
  def self.piece(want, x, y)
    return ULTRA_RUBBLE_DOOR if want[[x, y]]
    top    = !want.key?([x, y - 1])
    bottom = !want.key?([x, y + 1])
    left   = !want.key?([x - 1, y])
    right  = !want.key?([x + 1, y])
    row = top ? 0 : (bottom ? 2 : 1)
    col = left ? 0 : (right ? 2 : 1)
    ULTRA_RUBBLE_CORNER + row * 8 + col
  end

  def self.tick
    return unless Graphics.frame_count % 10 == 0
    loaded_maps.each { |map| apply(map) }
  end

  def self.apply(map)
    put = done(map)
    want = ULTRA_RUBBLE_TILESETS.include?(map.tileset_id) ? (@walls[map.map_id] || {}).merge(@rubble[map.map_id] || {}) : {}
    return if want.empty? && put.empty?
    data = map.data
    put.keys.each do |xy|
      next if want.key?(xy)
      _tile, orig = put.delete(xy)
      orig.each_with_index { |t, z| data[xy[0], xy[1], z] = t }
    end
    want.each_key do |(x, y)|
      next if x < 0 || y < 0 || x >= map.width || y >= map.height
      tile = piece(want, x, y)
      next if put[[x, y]] && put[[x, y]][0] == tile
      # not under the player's feet (later, once they've stepped off)
      next if map == $game_map && $game_player && $game_player.x == x && $game_player.y == y
      orig = put[[x, y]] ? put[[x, y]][1] : [data[x, y, 0], data[x, y, 1], data[x, y, 2]]
      data[x, y, 0] = tile
      [1, 2].each { |z| data[x, y, z] = orig[z] >= ULTRA_RUBBLE_FROM ? 0 : orig[z] }
      put[[x, y]] = [tile, orig]
    end
  rescue StandardError => e
    echoln("[UltraRubble] #{e.message}")
  end
end

NetworkClient.on("ultra_rubble") { |d| UltraRubble.receive(d) }
NetworkClient.on("ultra_walls")  { |d| UltraRubble.receive_walls(d) }
EventHandlers.add(:on_frame_update, :ultra_rubble, proc { UltraRubble.tick })
