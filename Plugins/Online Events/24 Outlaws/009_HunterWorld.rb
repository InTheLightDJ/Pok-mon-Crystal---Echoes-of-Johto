#===============================================================================
# The bounty hunters' world (Data/hunter_world.dat, built by
# ServerStuff/tools/make_hunter_world.js + .rb from Jack's map data): every
# map they walk, its spots (doors, edge crossings, street corners) and how
# many tiles it is between them. OutlawWorld.route plans a walk across maps
# (through doors, over map edges, on the train) the way Jack plans his.
#===============================================================================
module OutlawWorld
  FILE = "Data/hunter_world.dat"
  DOOR = 0
  EDGE = 1
  TRAIN = 2
  FLY = 3       # (not in the data: a hunter with no way on foot Flies, OutlawAgent#fly)
  EST = 1.3     # tiles walked per tile as the crow flies (for spots we have no count for)

  class << self
    def data
      @data ||= begin
        load_data(FILE)
      rescue StandardError
        { "maps" => {}, "towns" => [], "train" => 90 }
      end
    end

    def map(id); data["maps"][id]; end
    def known?(id); !map(id).nil?; end
    def region(id); map(id) ? map(id)["r"] : nil; end
    def town?(id); map(id) ? map(id)["town"] : false; end
    def outdoor?(id); map(id) ? map(id)["out"] : false; end
    def spots(id); map(id) ? map(id)["s"] : []; end
    def beat(id); map(id) ? map(id)["beat"] : []; end
    def look(id); map(id) ? map(id)["look"] : -1; end
    def towns; data["towns"]; end

    def cost(id, i, j)
      m = map(id)
      n = m["s"].length
      m["d"][(i * n) + j]
    end

    # spot index => the ways off the map from it [[to, to_spot, kind, dir]]
    def portals(id)
      @portals ||= {}
      @portals[id] ||= begin
        h = Hash.new { |hh, k| hh[k] = [] }
        (map(id) ? map(id)["p"] : []).each { |sp, to, tj, kind, dir| h[sp] << [to, tj, kind, dir] }
        h
      end
    end

    # the spot at (x, y), if there is one
    def spot_at(id, x, y)
      spots(id).index([x, y])
    end

    def spot_xy(id, i); spots(id)[i]; end

    # the doors of a map that lead inside somewhere they can look round:
    # [[spot, to, to_spot]]
    def house_doors(id)
      out = []
      portals(id).each do |sp, list|
        list.each do |to, tj, kind, _|
          next unless kind == DOOR && !outdoor?(to) && look(to) >= 0
          out << [sp, to, tj]
        end
      end
      out
    end

    # a portal near (x, y) on map id that goes to map `to` (the door you just took)
    def portal_near(id, x, y, to, range = 1)
      s = spots(id)
      portals(id).each do |sp, list|
        px, py = s[sp]
        next if (px - x).abs + (py - y).abs > range
        list.each { |t, tj, kind, dir| return [sp, t, tj, kind, dir] if t == to }
      end
      nil
    end

    #---------------------------------------------------------------------------
    # Routes: cheapest walk (Dijkstra over spots). starts: [[map, spot, cost]].
    # Goal: map `to`, at tile (tx, ty) if given (else any of its spots).
    # Returns [nodes, cost]: nodes [{ m:, x:, y:, c: tiles from the last node,
    # via: nil (walked) / DOOR / EDGE / TRAIN (came through one), dir: }], the
    # first being the start spot; or nil when there's no way.
    #---------------------------------------------------------------------------
    def route(starts, to, tx = nil, ty = nil, max_cost = 100_000)
      return nil unless known?(to)
      goal_spot = tx ? spot_at(to, tx, ty) : nil
      dist = {}
      prev = {}
      heap = []
      starts.each do |m, s, c|
        next unless known?(m) && s
        k = (m * 1000) + s
        next if dist[k] && dist[k] <= c
        dist[k] = c
        prev[k] = nil
        heap_push(heap, [c, k])
      end
      best = nil
      best_k = nil
      train = data["train"] || 90
      until heap.empty?
        c, k = heap_pop(heap)
        next if c > dist[k]
        break if best && c >= best
        break if c > max_cost
        m = k / 1000
        s = k % 1000
        if m == to
          extra = if goal_spot then cost(to, s, goal_spot)
                  elsif tx then ((spot_xy(to, s)[0] - tx).abs + (spot_xy(to, s)[1] - ty).abs) * EST
                  else 0
                  end
          if extra && extra >= 0 && (best.nil? || c + extra < best)
            best = c + extra
            best_k = k
          end
        end
        md = map(m)
        n = md["s"].length
        d = md["d"]
        base = s * n
        n.times do |j|
          next if j == s
          w = d[base + j]
          next if w < 0
          relax(dist, prev, heap, (m * 1000) + j, c + w, [k, nil, 0])
        end
        portals(m)[s].each do |t, tj, kind, dir|
          next unless known?(t)
          relax(dist, prev, heap, (t * 1000) + tj, c + (kind == TRAIN ? train : 1), [k, kind, dir])
        end
      end
      return nil unless best_k
      nodes = []
      k = best_k
      while k
        m = k / 1000
        s = k % 1000
        link = prev[k]
        x, y = spot_xy(m, s)
        c = link && link[1].nil? ? cost(m, link[0] % 1000, s) : (link && link[1] == TRAIN ? train : 0)
        nodes.unshift({ m: m, x: x, y: y, c: c, via: link ? link[1] : nil, dir: link ? link[2] : 0, spot: s })
        k = link ? link[0] : nil
      end
      if tx && (nodes.last[:x] != tx || nodes.last[:y] != ty)
        last = nodes.last
        nodes << { m: to, x: tx, y: ty, c: (((last[:x] - tx).abs + (last[:y] - ty).abs) * EST).round,
                   via: nil, dir: 0, spot: nil }
      end
      [nodes, best]
    end

    # cheapest cost from starts to each of `maps` (one search): { map => cost }
    def costs_to(starts, maps, max_cost = 100_000)
      want = maps.to_h { |m| [m, true] }
      found = {}
      dist = {}
      heap = []
      starts.each do |m, s, c|
        next unless known?(m) && s
        k = (m * 1000) + s
        dist[k] = c
        heap_push(heap, [c, k])
      end
      train = data["train"] || 90
      until heap.empty?
        c, k = heap_pop(heap)
        next if c > dist[k]
        break if c > max_cost
        m = k / 1000
        s = k % 1000
        found[m] ||= c if want[m]
        break if found.length == want.length
        md = map(m)
        n = md["s"].length
        d = md["d"]
        n.times do |j|
          w = d[(s * n) + j]
          next if j == s || w < 0
          nk = (m * 1000) + j
          next if dist[nk] && dist[nk] <= c + w
          dist[nk] = c + w
          heap_push(heap, [c + w, nk])
        end
        portals(m)[s].each do |t, tj, kind, _|
          next unless known?(t)
          nk = (t * 1000) + tj
          nc = c + (kind == TRAIN ? train : 1)
          next if dist[nk] && dist[nk] <= nc
          dist[nk] = nc
          heap_push(heap, [nc, nk])
        end
      end
      found
    end

    # starts from a tile with no spot: every spot of its map, as the crow flies
    def starts_near(m, x, y)
      spots(m).each_with_index.map { |(sx, sy), i| [m, i, (((sx - x).abs + (sy - y).abs) * EST).round] }
    end

    private

    def relax(dist, prev, heap, k, c, link)
      return if dist[k] && dist[k] <= c
      dist[k] = c
      prev[k] = link
      heap_push(heap, [c, k])
    end

    def heap_push(h, e)
      h << e
      i = h.length - 1
      while i > 0
        p = (i - 1) >> 1
        break if h[p][0] <= h[i][0]
        h[p], h[i] = h[i], h[p]
        i = p
      end
    end

    def heap_pop(h)
      top = h[0]
      last = h.pop
      unless h.empty?
        h[0] = last
        i = 0
        loop do
          l = (2 * i) + 1
          r = l + 1
          s = i
          s = l if l < h.length && h[l][0] < h[s][0]
          s = r if r < h.length && h[r][0] < h[s][0]
          break if s == i
          h[s], h[i] = h[i], h[s]
          i = s
        end
      end
      top
    end
  end
end
