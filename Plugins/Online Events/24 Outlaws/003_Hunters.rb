#===============================================================================
# Bounty hunters (client side, only while you have Steal on and a bounty:
# Outlaw.tier, from the server)
#
#   tier 1  Officer Jenny walks each town's streets: 1 a town, 2 from tier 2
#   tier 2  + Champions Cynthia and Lance
#   tier 3  + Red and Wes
#
# They live in the world, not on your screen: each one is somewhere on the
# map of Johto and Kanto all the time (OutlawAgent), walking real routes
# (009_HunterWorld.rb: doors, map edges, the Magnet Train), at walking pace,
# or hurrying when they've had news of you. On a map you're on (or one next
# to it you can see into) they're real people walking the tiles
# (OutlawHunter): round people, hopping ledges, through doors (in one, out of
# the other), over map edges. Leave a map and come back and they're where
# they'd have got to, not somewhere new. Fly off and they have to walk.
#
# Sight: a cone the way they face (it widens with distance), blocked by
# walls, buildings, trees, signs and people; standing in tall grass hides
# you from 3+ tiles away. Seen: "!", they hold still a beat (POUNCE), then
# chase (Jenny a bit slower than running shoes, Cynthia and Lance as fast as
# running shoes, Red and Wes as fast as the faster shoes). Go through a door
# with one on your heels and they come through it after you (as long as it
# takes them to get to it). Out of sight they go where they last saw you and
# look round, then give up. They catch you (next to you): a battle against a
# tuned team of your level. Lose and you're jailed (004_Jail.rb). Win and
# they're out for a while (and that's a crime).
#
# How they hunt (the elites; OutlawHunters.direct): news of you (a hunter's
# sighting, a nurse or shopkeeper calling it in, a tip every couple of
# minutes that says only which town or route you're on) goes round: the one
# nearest goes to where you were and searches there, the others each go to a
# different town round it to cut you off. No news for a while: they split up
# and sweep the towns no one has looked in lately, walking the streets and
# checking houses. Jenny stays in her town (unless she's chasing you), and
# goes to see if news puts you there. The bounty radio (005_BountyRadio.rb)
# says where the elites are.
#===============================================================================
module OutlawHunters
  # towns and cities (the Townsfolk maps): Jenny walks these
  TOWNS = [92, 98, 108, 118, 127, 134, 137, 143, 145, 149,
           156, 159, 162, 166, 171, 174, 176, 181, 185]
  # never: jail, the GTS, the Battle Tower, the far-off places, the New Dimension, Ghost Town
  NO_MAPS = [515, 90, 128, 141, 280, 281, 282, 283, 449, 453, 463, 484, 508, 510]

  HUNTERS = {
    jenny:   { tier: 1, short: "Officer Jenny",type: :POKEMONTRAINER_23,  charset: "trainer_POKEMONTRAINER_23",  name: "Officer Jenny",
               sight: 4, patrol: 3, chase: 3.5, elite: false, plus: 0,
               hello: "Freeze! You're wanted, and I've got a warrant with your name on it!",
               lose: "Ugh! You won't get far, I'll radio ahead!" },
    cynthia: { tier: 2, short: "Cynthia",type: :POKEMONTRAINER_317, charset: "trainer_POKEMONTRAINER_317", name: "Champion Cynthia",
               sight: 7, patrol: 3, chase: 4, elite: true, plus: 3,
               hello: "So you're the one everyone's talking about. Let's see if you're worth the bounty.",
               lose: "...Impressive. But running doesn't make it go away." },
    lance:   { tier: 2, short: "Lance",type: :CHAMPION_Lance,     charset: "trainer_CHAMPION_Lance",     name: "Champion Lance",
               sight: 7, patrol: 3, chase: 4, elite: true, plus: 3,
               hello: "Stealing other trainers' Pokémon? That ends right here!",
               lose: "I'll be back. Count on it." },
    red:     { tier: 3, short: "Red",type: :POKEMONTRAINER_125, charset: "trainer_POKEMONTRAINER_125", name: "Red",
               sight: 8, patrol: 3, chase: 4.5, elite: true, plus: 5,
               hello: "...", lose: "..." },
    wes:     { tier: 3, short: "Wes",type: :POKEMONTRAINER_132, charset: "trainer_POKEMONTRAINER_132", name: "Wes",
               sight: 8, patrol: 3, chase: 4.5, elite: true, plus: 5,
               hello: "A Pokémon thief, huh? Takes one to know one. Hand it over.",
               lose: "Tch. Not bad... for a small-timer." }
  }

  # [species, ability, nature, item, moves, EVs (252 each; +4 HP or Def)]
  TEAMS = {
    jenny: [
      [:ARCANINE,  :INTIMIDATE, :ADAMANT, :LIFEORB,     [:FLAREBLITZ, :EXTREMESPEED, :WILDCHARGE, :CLOSECOMBAT], [:ATTACK, :SPEED]],
      [:GRANBULL,  :INTIMIDATE, :ADAMANT, :LEFTOVERS,   [:PLAYROUGH, :EARTHQUAKE, :CLOSECOMBAT, :THUNDERWAVE],   [:ATTACK, :HP]],
      [:MAGNEZONE, :MAGNETPULL, :MODEST,  :CHOICESPECS, [:THUNDERBOLT, :FLASHCANNON, :VOLTSWITCH, :BODYPRESS],   [:SPECIAL_ATTACK, :HP]],
      [:LUCARIO,   :JUSTIFIED,  :JOLLY,   :LIFEORB,     [:SWORDSDANCE, :CLOSECOMBAT, :EXTREMESPEED, :METEORMASH], [:ATTACK, :SPEED]],
      [:MACHAMP,   :NOGUARD,    :ADAMANT, :ASSAULTVEST, [:DYNAMICPUNCH, :KNOCKOFF, :STONEEDGE, :BULLETPUNCH],    [:ATTACK, :HP]],
      [:HOUNDOOM,  :FLASHFIRE,  :TIMID,   :FOCUSSASH,   [:DARKPULSE, :FLAMETHROWER, :NASTYPLOT, :SLUDGEBOMB],    [:SPECIAL_ATTACK, :SPEED]]
    ],
    cynthia: [
      [:SPIRITOMB, :PRESSURE,    :CAREFUL, :LEFTOVERS,   [:SHADOWSNEAK, :SUCKERPUNCH, :WILLOWISP, :PAINSPLIT],   [:HP, :SPECIAL_DEFENSE]],
      [:ROSERADE,  :NATURALCURE, :TIMID,   :FOCUSSASH,   [:SLUDGEBOMB, :ENERGYBALL, :SHADOWBALL, :SLEEPPOWDER],  [:SPECIAL_ATTACK, :SPEED]],
      [:TOGEKISS,  :SERENEGRACE, :TIMID,   :LEFTOVERS,   [:AIRSLASH, :DAZZLINGGLEAM, :NASTYPLOT, :ROOST],        [:SPECIAL_ATTACK, :SPEED]],
      [:LUCARIO,   :INNERFOCUS,  :TIMID,   :LIFEORB,     [:AURASPHERE, :FLASHCANNON, :NASTYPLOT, :VACUUMWAVE],   [:SPECIAL_ATTACK, :SPEED]],
      [:MILOTIC,   :MARVELSCALE, :BOLD,    :LEFTOVERS,   [:SCALD, :ICEBEAM, :RECOVER, :HAZE],                    [:HP, :DEFENSE]],
      [:GARCHOMP,  :ROUGHSKIN,   :JOLLY,   :CHOICESCARF, [:EARTHQUAKE, :OUTRAGE, :STONEEDGE, :FIREFANG],         [:ATTACK, :SPEED]]
    ],
    lance: [
      [:AERODACTYL, :ROCKHEAD,   :JOLLY,   :FOCUSSASH,   [:STONEEDGE, :EARTHQUAKE, :DUALWINGBEAT, :STEALTHROCK], [:ATTACK, :SPEED]],
      [:GYARADOS,   :INTIMIDATE, :JOLLY,   :LEFTOVERS,   [:DRAGONDANCE, :WATERFALL, :EARTHQUAKE, :ICEFANG],      [:ATTACK, :SPEED]],
      [:CHARIZARD,  :BLAZE,      :TIMID,   :LIFEORB,     [:FLAMETHROWER, :AIRSLASH, :DRAGONPULSE, :FOCUSBLAST],  [:SPECIAL_ATTACK, :SPEED]],
      [:KINGDRA,    :SWIFTSWIM,  :MODEST,  :CHOICESPECS, [:HYDROPUMP, :DRACOMETEOR, :ICEBEAM, :SURF],            [:SPECIAL_ATTACK, :SPEED]],
      [:SALAMENCE,  :INTIMIDATE, :ADAMANT, :LIFEORB,     [:DRAGONDANCE, :OUTRAGE, :EARTHQUAKE, :AERIALACE],      [:ATTACK, :SPEED]],
      [:DRAGONITE,  :MULTISCALE, :ADAMANT, :LUMBERRY,    [:DRAGONDANCE, :EXTREMESPEED, :EARTHQUAKE, :FIREPUNCH], [:ATTACK, :SPEED]]
    ],
    red: [
      [:LAPRAS,    :WATERABSORB, :MODEST,  :LEFTOVERS,   [:FREEZEDRY, :HYDROPUMP, :THUNDERBOLT, :ICEBEAM],       [:SPECIAL_ATTACK, :HP]],
      [:SNORLAX,   :THICKFAT,    :ADAMANT, :LEFTOVERS,   [:BODYSLAM, :EARTHQUAKE, :CURSE, :REST],                [:HP, :ATTACK]],
      [:VENUSAUR,  :OVERGROW,    :MODEST,  :BLACKSLUDGE, [:GIGADRAIN, :SLUDGEBOMB, :SLEEPPOWDER, :SYNTHESIS],    [:SPECIAL_ATTACK, :HP]],
      [:BLASTOISE, :TORRENT,     :MODEST,  :WHITEHERB,   [:HYDROPUMP, :ICEBEAM, :AURASPHERE, :RAPIDSPIN],        [:SPECIAL_ATTACK, :HP]],
      [:CHARIZARD, :BLAZE,       :TIMID,   :LIFEORB,     [:FLAMETHROWER, :AIRSLASH, :DRAGONPULSE, :FOCUSBLAST],  [:SPECIAL_ATTACK, :SPEED]],
      [:PIKACHU,   :STATIC,      :TIMID,   :LIGHTBALL,   [:THUNDERBOLT, :SURF, :GRASSKNOT, :VOLTSWITCH],         [:SPECIAL_ATTACK, :SPEED]]
    ],
    wes: [
      [:HERACROSS, :GUTS,         :JOLLY,   :FLAMEORB,    [:MEGAHORN, :CLOSECOMBAT, :KNOCKOFF, :STONEEDGE],       [:ATTACK, :SPEED]],
      [:SCIZOR,    :TECHNICIAN,   :ADAMANT, :CHOICEBAND,  [:BULLETPUNCH, :UTURN, :KNOCKOFF, :SUPERPOWER],         [:ATTACK, :HP]],
      [:METAGROSS, :CLEARBODY,    :JOLLY,   :LIFEORB,     [:METEORMASH, :ZENHEADBUTT, :EARTHQUAKE, :BULLETPUNCH], [:ATTACK, :SPEED]],
      [:TYRANITAR, :SANDSTREAM,   :ADAMANT, :CHOICEBAND,  [:STONEEDGE, :CRUNCH, :EARTHQUAKE, :ICEPUNCH],          [:ATTACK, :HP]],
      [:UMBREON,   :SYNCHRONIZE,  :CALM,    :LEFTOVERS,   [:FOULPLAY, :MOONLIGHT, :TOXIC, :PROTECT],              [:HP, :SPECIAL_DEFENSE]],
      [:ESPEON,    :MAGICBOUNCE,  :TIMID,   :LIFEORB,     [:PSYCHIC, :SHADOWBALL, :DAZZLINGGLEAM, :CALMMIND],     [:SPECIAL_ATTACK, :SPEED]]
    ]
  }

  JENNY_DOWN   = 600          # seconds a beaten Jenny's town lies low (in a house)
  ELITE_FIRST  = [45, 90]     # seconds before the first tip about you reaches the elites
  ELITE_BEATEN = 600          # seconds a beaten elite is off the job
  SEARCH_TIME  = [60, 100]    # seconds an elite works a town (its streets and houses)
  TRACK_TIME   = [30, 50]     # seconds they search round where you were last seen
  INSIDE_TIME  = [3.0, 6.0]   # seconds looking round a house
  HOUSE_CHANCE = 35           # % a walk on a town's streets ends at a door they check
  NEAR_HOUSE   = 55           # % (searching where you were seen) they check a door near it
  TIP_EVERY    = [100, 160]   # seconds: someone tells them which town or route you're on
  RADIO_DELAY  = [2.0, 5.0]   # seconds before the others hear of a sighting
  STALE        = 150          # seconds: news older than this, they sweep the towns instead
  SWEPT_AGAIN  = 300          # seconds before a swept town is worth another look
  GIVE_UP      = { false => 6.0, true => 15.0 }   # seconds out of sight before they stop chasing
  LOOK_AROUND  = 4.0
  POUNCE       = [10, 20]     # frames between the "!" and the run at you: they hold still
  PACE         = { walk: 0.27, hurry: 0.17 }       # seconds a tile, off your screen
  BODY_SPEED   = { walk: 3, hurry: 4 }             # on it (Game_Character move speeds)
  PERSON_COST  = 12           # walking round someone in the way vs. squeezing past (tiles)
  FOLLOW_EXTRA = 0.6          # seconds on top of the walk to the door you took
  FOLLOW_MIN   = 4.0          # ...but never sooner than this: a breather inside
  FLY_SECS     = [45, 75]     # no way there on foot (Mahogany, Blackthorn, Cianwood...): they Fly
  FLY_COST     = 400          # ...which is worth this many tiles when choosing who goes
  DIRS = [2, 4, 6, 8]
  STEP = { 2 => [0, 1], 4 => [-1, 0], 6 => [1, 0], 8 => [0, -1] }
  LEDGE_WAY = { 7 => 2, 11 => 4, 13 => 6, 14 => 8 }   # a ledge's passage => the way you hop it

  @agents = []           # OutlawAgent: every hunter, wherever they are
  @intel  = nil          # the latest news of you { id, m, x, y, at, how, by, heard }
  @intel_seq = 0
  @assigned  = 0         # the news they've been sent out on
  @swept     = {}        # town => when someone last worked it
  @jenny_down = {}       # town => uptime its Jennies come back out
  @next_tip  = nil
  @map_id    = nil
  @last_pos  = nil       # [map, x, y] last frame (the door you took)
  @last_outdoor = nil    # the last town/route you were on

  class << self
    attr_reader :agents, :intel

    def now; System.uptime; end

    # the ones you could see right now (a body on a map that's loaded)
    def hunters
      @agents.map(&:body).compact
    end

    # where they can be shown: not in jail, the Ghost Prison, a tag game, or
    # a place they never go
    def showable?
      return false unless Outlaw.online?
      return false if defined?(OutlawJail) && OutlawJail.active?
      return false if defined?(GhostPrison) && GhostPrison.active?
      return false if defined?(NetworkTagGame) && NetworkTagGame.active?
      return false if NO_MAPS.include?($game_map.map_id)
      true
    end

    def active?
      showable? && Outlaw.steal_on? && Outlaw.tier > 0
    end

    # who's after you (the hunt goes on while you're somewhere they can't come)
    def wanted_tier
      return 0 if defined?(OutlawJail) && OutlawJail.active?
      Outlaw.tier
    end

    def jailed?
      defined?(OutlawJail) && OutlawJail.active?
    end

    def outdoor?(map_id = $game_map.map_id)
      GameData::MapMetadata.try_get(map_id)&.outdoor_map ? true : false
    end

    #---------------------------------------------------------------------------
    # The maps you can see: the one you're on and the ones next to it
    #---------------------------------------------------------------------------
    def loaded_map(id)
      return nil unless $map_factory && $map_factory.hasMap?(id)
      $map_factory.getMap(id, false)
    end

    # you, in map `map`'s tiles (nil: it isn't next to yours)
    def player_in(map)
      id = map.map_id
      return [$game_player.x, $game_player.y] if id == $game_map.map_id
      return nil unless $map_factory.areConnected?($game_map.map_id, id)
      $map_factory.getRelativePos(id, 0, 0, $game_map.map_id, $game_player.x, $game_player.y)
    end

    # on your screen (a tile's margin round it)
    def on_screen?(x, y, map = $game_map)
      p = player_in(map)
      return false unless p
      half_w = (Graphics.width / Game_Map::TILE_WIDTH / 2) + 1
      half_h = (Graphics.height / Game_Map::TILE_HEIGHT / 2) + 1
      (x - p[0]).abs <= half_w && (y - p[1]).abs <= half_h
    end

    def body_on_screen?(b)
      on_screen?(b.x, b.y, b.map)
    end

    def sfx(name, map, x, y)
      pbSEPlay(name) rescue nil if on_screen?(x, y, map)
    end

    #---------------------------------------------------------------------------
    # Tiles (remembered per map; events and people are looked at live)
    #---------------------------------------------------------------------------
    def walk_ok?(map, x, y, d)
      @pass ||= {}
      h = (@pass[map.map_id] ||= {})
      k = (((y * 4096) + x) * 10) + d
      v = h[k]
      return v unless v.nil?
      h[k] = map.passable?(x, y, d) ? true : false
    end

    # not water, ice or a ledge
    def tile_ok?(map, x, y)
      @tiles ||= {}
      h = (@tiles[map.map_id] ||= {})
      k = (y * 4096) + x
      v = h[k]
      return v unless v.nil?
      t = map.terrain_tag(x, y)
      h[k] = !(t.can_surf || t.ice || t.ledge)
    rescue StandardError
      false
    end

    # a ledge here: the way you hop it (nil: not a ledge)
    def ledge_way(map, x, y)
      @ledges ||= {}
      h = (@ledges[map.map_id] ||= {})
      k = (y * 4096) + x
      return h[k] if h.key?(k)
      h[k] = begin
        way = nil
        [2, 1, 0].each do |z|
          tid = map.data[x, y, z]
          next if tid.nil? || tid == 0
          next unless GameData::TerrainTag.try_get(map.terrain_tags[tid]).ledge
          way = LEDGE_WAY[map.passages[tid] & 0x0f]
          break
        end
        way
      rescue StandardError
        nil
      end
    end

    def standable?(map, x, y)
      map.valid?(x, y) && tile_ok?(map, x, y) && DIRS.any? { |d| walk_ok?(map, x, y, d) }
    end

    # something solid stands here: :event (someone/something they can squeeze
    # past if they must), :player / :hunter (never), nil
    def occupant(map, x, y, except = nil)
      p = player_in(map)
      return :player if p && p[0] == x && p[1] == y
      @agents.each do |a|
        b = a.body
        next if b.nil? || b.equal?(except) || !b.map.equal?(map)
        return :hunter if b.x == x && b.y == y
      end
      map.events.each_value do |e|
        return :event if e.at_coordinate?(x, y) && !e.through
      end
      nil
    end

    # your following Pokémon stands at (x, y) on map (hunters walk through it)
    def follower_at?(map, x, y)
      return false unless $game_temp&.followers
      $game_temp.followers.each_follower do |e, _|
        return true if e.map_id == map.map_id && e.x == x && e.y == y
      end
      false
    rescue StandardError
      false
    end

    # everything solid on a map right now (for a path search): [x, y] => kind
    def occupancy(map, except = nil)
      set = {}
      map.events.each_value { |e| set[[e.x, e.y]] = :event unless e.through }
      @agents.each do |a|
        b = a.body
        next if b.nil? || b.equal?(except) || !b.map.equal?(map)
        set[[b.x, b.y]] = :hunter
      end
      p = player_in(map)
      set[[p[0], p[1]]] = :player if p
      set
    end

    # a free tile at or round (x, y) to put someone on
    def free_near(map, x, y)
      [[0, 0], [0, 1], [1, 0], [-1, 0], [0, -1], [1, 1], [-1, 1], [1, -1], [-1, -1],
       [0, 2], [2, 0], [-2, 0], [0, -2]].each do |dx, dy|
        nx = x + dx
        ny = y + dy
        next unless standable?(map, nx, ny) && occupant(map, nx, ny).nil?
        return [nx, ny]
      end
      nil
    end

    # (x, y) is a door / warp on map id (you go through it, not onto it)
    def door_tile?(id, x, y)
      s = OutlawWorld.spot_at(id, x, y)
      return false unless s
      OutlawWorld.portals(id)[s].any? { |p| p[2] == OutlawWorld::DOOR }
    end

    #---------------------------------------------------------------------------
    # Ways across a map: cheapest by tiles (a ledge hopped its way 2, past
    # someone in the way PERSON_COST). find_path => [[dir, how], ...] (how:
    # :walk / :jump / :through) to (tx, ty), or to next to it with near; nil
    # if there's none. tile_costs => { [x, y] => cost }.
    #---------------------------------------------------------------------------
    def find_path(map, sx, sy, tx, ty, near = false, who = nil, limit = 6000)
      goal = if near
               ->(x, y) { (x - tx).abs + (y - ty).abs == 1 }
             else
               ->(x, y) { x == tx && y == ty }
             end
      return [] if goal.call(sx, sy)
      found = nil
      prev = {}
      expand(map, sx, sy, who, limit, prev) do |x, y|
        next false unless goal.call(x, y)
        found = [x, y]
        true
      end
      return nil unless found
      out = []
      k = found
      while (link = prev[k])
        out.unshift([link[1], link[2]])
        k = link[0]
      end
      out
    end

    def tile_costs(map, sx, sy, who = nil, limit = 6000)
      cost = {}
      expand(map, sx, sy, who, limit, {}, cost) { false }
      cost
    end

    # the tiles a path walks through, after each step
    def walk_tiles(sx, sy, path)
      x = sx
      y = sy
      path.map do |d, how|
        n = how == :jump ? 2 : 1
        x += STEP[d][0] * n
        y += STEP[d][1] * n
        [x, y]
      end
    end

    # cheapest-first over the map's tiles; the block says when to stop
    def expand(map, sx, sy, who, limit, prev, cost = {})
      occ = occupancy(map, who)
      cost[[sx, sy]] = 0
      buckets = [[[sx, sy]]]
      seen = 0
      c = 0
      while c < buckets.length
        (buckets[c] || []).each do |x, y|
          next if cost[[x, y]] != c
          return if (seen += 1) > limit
          return if (x != sx || y != sy) && yield(x, y)
          DIRS.each do |d|
            dx, dy = STEP[d]
            nx = x + dx
            ny = y + dy
            next unless map.valid?(nx, ny)
            how = :walk
            step = 1
            way = ledge_way(map, nx, ny)
            if way
              next unless way == d && walk_ok?(map, x, y, d)
              nx += dx
              ny += dy
              next unless standable?(map, nx, ny) && occ[[nx, ny]].nil?
              how = :jump
              step = 2
            else
              next unless tile_ok?(map, nx, ny)
              next unless walk_ok?(map, x, y, d) && walk_ok?(map, nx, ny, 10 - d)
              case occ[[nx, ny]]
              when :player, :hunter then next
              when :event
                how = :through
                step = PERSON_COST
              end
            end
            nc = c + step
            k = [nx, ny]
            next if cost[k] && cost[k] <= nc
            cost[k] = nc
            prev[k] = [[x, y], d, how]
            (buckets[nc] ||= []) << k
          end
        end
        c += 1
      end
    end

    # what it costs to get from (x, y) on a loaded map to each of its spots
    def spot_costs(map, x, y)
      id = map.map_id
      return {} unless OutlawWorld.known?(id)
      costs = tile_costs(map, x, y)
      out = {}
      OutlawWorld.spots(id).each_with_index do |(sx, sy), i|
        c = costs[[sx, sy]]
        if c.nil? && door_tile?(id, sx, sy)
          # a door: from the tile in front of it
          c = DIRS.map { |d| costs[[sx + STEP[d][0], sy + STEP[d][1]]] }.compact.min
          c += 1 if c
        end
        out[i] = c if c
      end
      out
    end

    #---------------------------------------------------------------------------
    # Every frame
    #---------------------------------------------------------------------------
    def tick
      return unless $scene.is_a?(Scene_Map) && $game_map && $map_factory
      t = now
      if $game_map.map_id != @map_id
        # over a map edge the maps stay loaded (and everyone on them); a
        # door, Fly, a warp: a new set of maps
        seam = @map_id && $map_factory.hasMap?(@map_id)
        left_map(@last_pos) if @last_pos && !seam
        @map_id = $game_map.map_id
        @last_outdoor = @map_id if OutlawWorld.known?(@map_id) && OutlawWorld.outdoor?(@map_id)
      end
      @last_pos = [$game_map.map_id, $game_player.x, $game_player.y]
      tier = wanted_tier
      if jailed?
        reset_all
        return
      end
      if tier > 0 && Outlaw.steal_on?
        staff(tier, t)
      else
        @agents.each(&:retire!)
      end
      return if @agents.empty?
      @agents.each { |a| a.update(t) }
      direct(t) if tier > 0
      show = showable?
      embody_all(show, t)
      paused = !Outlaw.free?
      bodies = hunters
      bodies.each { |b| b.think unless paused }
      bodies.each(&:refresh)
      if tier > 0 && show && !paused
        caught = bodies.find(&:arrest?)
        arrest(caught) if caught
      end
      # retired and out of sight: gone
      @agents.each { |a| a.unbody! if a.retired? && a.body && !body_on_screen?(a.body) }
      @agents.reject!(&:done?)
      @next_tip = nil if @agents.empty?
    end

    def reset_all
      @agents.each { |a| a.body&.vanish }
      @agents.clear
      @intel = nil
      @next_tip = nil
      @swept.clear
    end

    # a body on a map that's not loaded any more (or you're somewhere they
    # can't be shown): off the screen, carrying on unseen. Anyone whose spot
    # is on a loaded map: there they are
    def embody_all(show, t)
      @agents.each do |a|
        b = a.body
        next unless b
        a.unbody! if !show || !loaded_map(b.map_id).equal?(b.map)
      end
      return unless show
      @agents.each do |a|
        next if a.body || a.following? || !OutlawWorld.known?(a.m)
        map = loaded_map(a.m)
        a.embody(map, t) if map
      end
    end

    # you left this map through a door (or flew, or warped): whoever was
    # chasing you comes through the same door, as long as it takes them to
    # walk to it; the rest carry on from where they stood
    def left_map(old)
      om, ox, oy = old
      here = [$game_map.map_id, $game_player.x, $game_player.y]
      door = OutlawWorld.known?(om) ? OutlawWorld.portal_near(om, ox, oy, here[0]) : nil
      lost_you = false
      @agents.each do |a|
        b = a.body
        next unless b
        if b.chasing? && b.saw_recently?(6) && a.can_spot?
          if door && OutlawWorld.known?(here[0]) && !NO_MAPS.include?(here[0])
            path = find_path(b.map, b.x, b.y, ox, oy, true, b, 3000)
            steps = path ? path.length + 1 : (b.x - ox).abs + (b.y - oy).abs
            a.follow!(om, ox, oy, here, now + [(steps * b.secs_per_tile) + FOLLOW_EXTRA, FOLLOW_MIN].max)
            next
          end
          lost_you = true
        end
        a.unbody!
      end
      # gone in a flash (Fly, Teleport...): all they know is where you were
      learn(om, ox, oy, :lost, nil, rand(RADIO_DELAY[0]..RADIO_DELAY[1])) if lost_you && OutlawWorld.known?(om)
    end

    #---------------------------------------------------------------------------
    # Who's out there
    #---------------------------------------------------------------------------
    def staff(tier, t)
      want_jenny = tier >= 2 ? 2 : 1
      TOWNS.each do |town|
        next unless OutlawWorld.known?(town)
        next if (@jenny_down[town] || 0) > t
        have = @agents.count { |a| a.key == :jenny && a.home == town && !a.retired? }
        (want_jenny - have).times { spawn_jenny(town) }
      end
      HUNTERS.each do |key, h|
        next unless h[:elite]
        mine = @agents.select { |a| a.key == key && !a.retired? }
        if h[:tier] > tier
          mine.each(&:retire!)
        elsif mine.empty?
          spawn_elite(key, t)
        end
      end
    end

    def spawn_jenny(town)
      a = OutlawAgent.new(:jenny, town)
      beat = OutlawWorld.beat(town)
      beat = (0...OutlawWorld.spots(town).length).to_a if beat.empty?
      map = loaded_map(town)
      if map
        # you're in her town: she's somewhere you can't see, or comes out of a house
        off = beat.reject { |i| on_screen?(*OutlawWorld.spot_xy(town, i), map) }
        if off.empty?
          door = OutlawWorld.house_doors(town).sample
          if door
            a.place(door[1], *OutlawWorld.spot_xy(door[1], door[2]))
            a.task_beat
            @agents << a
            return
          end
          off = beat
        end
        a.place(town, *OutlawWorld.spot_xy(town, off.sample))
      else
        a.place(town, *OutlawWorld.spot_xy(town, beat.sample))
      end
      a.task_beat
      @agents << a
    end

    # somewhere off in your region, a good way from you
    def spawn_elite(key, t)
      here = player_place || 127
      region = OutlawWorld.region(here) || "Johto"
      towns = TOWNS.select { |m| OutlawWorld.known?(m) && OutlawWorld.region(m) == region && !loaded_map(m) }
      towns = TOWNS.select { |m| OutlawWorld.known?(m) && !loaded_map(m) } if towns.empty?
      return if towns.empty?
      far = OutlawWorld.costs_to(OutlawWorld.starts_near(here, *(spot_of_player || [0, 0])), towns)
      pick = towns.sort_by { |m| -(far[m] || 0) }.first([towns.length / 2, 1].max).sample
      beat = OutlawWorld.beat(pick)
      s = beat.empty? ? 0 : beat.sample
      a = OutlawAgent.new(key)
      a.place(pick, *OutlawWorld.spot_xy(pick, s))
      @agents << a
      @next_tip ||= t + rand(ELITE_FIRST[0]..ELITE_FIRST[1])
    end

    # where a tip puts you: this map if it's a town or route; inside, the
    # street you came in from
    def player_place
      m = $game_map.map_id
      return m if OutlawWorld.known?(m) && OutlawWorld.outdoor?(m)
      @last_outdoor if @last_outdoor && OutlawWorld.known?(@last_outdoor)
    end

    def spot_of_player
      m = $game_map.map_id
      OutlawWorld.known?(m) && OutlawWorld.outdoor?(m) ? [$game_player.x, $game_player.y] : nil
    end

    def region_towns(m)
      r = OutlawWorld.region(m)
      TOWNS.select { |t| OutlawWorld.known?(t) && OutlawWorld.region(t) == r }
    end

    #---------------------------------------------------------------------------
    # News of you
    #---------------------------------------------------------------------------
    def learn(m, x, y, how, by = nil, delay = 0)
      return unless OutlawWorld.known?(m)
      t = now
      @intel_seq += 1
      @intel = { id: @intel_seq, m: m, x: x, y: y, at: t, how: how, by: by, heard: t + delay }
    end

    # a hunter saw you (the others hear in a few seconds)
    def sighted(agent, m, x, y)
      learn(m, x, y, :seen, agent, rand(RADIO_DELAY[0]..RADIO_DELAY[1]))
    end

    # a hunter lost you: where they last saw you
    def lost_sight(agent, m, x, y)
      learn(m, x, y, :lost, agent, rand(RADIO_DELAY[0]..RADIO_DELAY[1]))
    end

    # a nurse or shopkeeper turned you away and called it in
    def report_here
      return unless wanted_tier > 0 && !@agents.empty?
      m = $game_map.map_id
      if OutlawWorld.known?(m)
        learn(m, $game_player.x, $game_player.y, :report, nil, 3.0)
      elsif (o = player_place)
        learn(o, nil, nil, :report, nil, 3.0)
      end
    end

    def tip(t)
      return unless @next_tip && t >= @next_tip
      @next_tip = t + rand(TIP_EVERY[0]..TIP_EVERY[1])
      return if @intel && t - @intel[:at] < TIP_EVERY[0]   # they've fresher news
      m = player_place
      learn(m, nil, nil, :tip) if m
    end

    def swept!(town)
      @swept[town] = now
    end

    #---------------------------------------------------------------------------
    # Who goes where
    #---------------------------------------------------------------------------
    def direct(t)
      return if t < (@direct_at || 0)
      @direct_at = t + 0.5
      tip(t)
      i = @intel
      if i && i[:id] != @assigned && t >= i[:heard]
        @assigned = i[:id]
        plan_hunt(i) if t - i[:at] < STALE
        return
      end
      @agents.each { |a| sweep(a) if a.elite? && a.idle? && a.available? }
    end

    # the nearest goes where you were; the rest to the towns round it, one
    # each (the way you'd run); Jenny checks it out if it's her town
    def plan_hunt(i)
      @agents.each do |a|
        next unless a.key == :jenny && a.home == i[:m] && a.available? && a.by_news?(i)
        a.task_track(i)
      end
      free = @agents.select { |a| a.elite? && a.available? }
      return if free.empty?
      costs = free.to_h { |a| [a, OutlawWorld.costs_to(a.start_points[0], [i[:m]])[i[:m]]] }
      tracker = i[:by] if i[:by] && free.include?(i[:by])
      tracker ||= free.min_by { |a| costs[a] || FLY_COST }   # (no way on foot: they'd Fly)
      tracker.task_track(i)
      rest = free - [tracker]
      return if rest.empty?
      from = i[:x] ? OutlawWorld.starts_near(i[:m], i[:x], i[:y]) : OutlawWorld.spots(i[:m]).each_index.map { |s| [i[:m], s, 0] }
      near = OutlawWorld.costs_to(from, region_towns(i[:m]) - [i[:m]])
      taken = @agents.select { |a| a.elite? && !free.include?(a) }.map(&:town).compact
      cands = near.keys.reject { |m| taken.include?(m) }.sort_by { |m| near[m] }.first(rest.length + 2)
      their = rest.to_h { |a| [a, OutlawWorld.costs_to(a.start_points[0], cands)] }
      cands.each do |town|
        break if rest.empty?
        a = rest.min_by { |x| their[x][town] || FLY_COST }
        rest.delete(a) if a.task_town(town, :cutoff, :hurry)
      end
      rest.each { |a| sweep(a) }
    end

    # no news: a town no one's looked at lately, near where you were last heard of
    def sweep(a)
      t = now
      ref = @intel ? @intel[:m] : (player_place || a.m)
      towns = region_towns(ref)
      towns = TOWNS.select { |m| OutlawWorld.known?(m) } if towns.empty?
      taken = @agents.select { |x| x.elite? && !x.equal?(a) }.map(&:town).compact
      cands = towns.reject { |m| taken.include?(m) || (@swept[m] && t - @swept[m] < SWEPT_AGAIN) || m == a.town }
      cands = towns.reject { |m| taken.include?(m) } if cands.empty?
      return if cands.empty?
      start = OutlawWorld.spots(ref).each_index.map { |s| [ref, s, 0] }
      near = OutlawWorld.costs_to(start, cands)
      pick = cands.select { |m| near[m] }.sort_by { |m| near[m] }.first(3).sample || cands.sample
      @swept[pick] = t
      a.task_town(pick, :sweep, :walk)
    end

    #---------------------------------------------------------------------------
    # The bounty radio: what we "heard" about the elites (yours only)
    #---------------------------------------------------------------------------
    def town_name(id)
      name = pbGetMapNameFromId(id).to_s rescue ""
      name = name.split(" ").map(&:capitalize).join(" ") if name == name.upcase
      name.empty? ? _INTL("town") : name
    end

    def radio_lines
      tier = wanted_tier
      return [] if tier <= 0
      out = []
      out << _INTL("Officer Jenny has a patrol in every town. Mind the uniforms.")
      HUNTERS.each do |key, h|
        next unless h[:elite] && h[:tier] <= tier
        a = @agents.find { |x| x.key == key && !x.retired? }
        next unless a
        who = h[:short]
        if a.body&.chasing? || a.following?
          out << _INTL("This just in: {1} is chasing somebody down right now! Run, whoever you are!", who)
          next
        end
        if a.resting?
          out << _INTL("{1} is off the job for a bit after a rough battle. Some outlaw got lucky.", who)
          next
        end
        next unless a.town
        at = town_name(a.town)
        line = case a.phase
               when :house, :leaving
                 _INTL("{1} is knocking on doors in {2}. Anybody hiding in there, keep quiet!", who, at)
               when :streets
                 if key == :red
                   _INTL("Red was seen in {1}. Didn't say a word. Never does.", at)
                 else
                   [_INTL("We just talked to {1} in {2}. Says they're combing the streets.", who, at),
                    _INTL("{1} is walking the streets of {2} with a wanted poster in hand.", who, at)].sample
                 end
               when :travel
                 from = a.from_town || a.m
                 _INTL("{1} just left {2}, headed for {3}.", who, town_name(from), at)
               end
        out << line if line
      end
      out
    end

    #---------------------------------------------------------------------------
    # Caught
    #---------------------------------------------------------------------------
    def arrest(h)
      d = h.data
      h.face_player
      pbTurnTowardEvent($game_player, h) rescue nil
      pbSEPlay("Exclaim") rescue nil
      pbMessage(_INTL("{1}: {2}", d[:name], _INTL(d[:hello])))
      unless $player.party.any? { |p| p && !p.egg? && p.hp > 0 }
        pbMessage(_INTL("{1}: No Pokémon left to fight with? Then you're coming quietly.", d[:name]))
        busted(h, true)
        return
      end
      # come quietly (half the jail time, no fight) or fight your way out
      cmds = [_INTL("Fight"), _INTL("Surrender")]
      if pbMessage(_INTL("Come quietly and you'll get less time. Fight, and it's another crime if you win..."), cmds, 2) == 1
        pbMessage(_INTL("{1}: Smart choice. Hands where I can see them.", d[:name]))
        busted(h, true)
        return
      end
      trainer = make_trainer(h.key)
      setBattleRule("canLose")
      outcome = TrainerBattle.start_core(trainer)
      if outcome == Battle::Outcome::WIN
        pbMessage(_INTL("{1}: {2}", d[:name], _INTL(d[:lose])))
        NetworkClient.send_msg({ action: "outlaw_crime", kind: "assault", hunter: h.key.to_s })
        if d[:elite]
          h.agent.task_rest(ELITE_BEATEN)   # walks off, licking their wounds
        else
          town = h.agent.home
          @jenny_down[town] = now + JENNY_DOWN
          @agents.each { |a| a.lay_low(@jenny_down[town]) if a.key == :jenny && a.home == town }
        end
        h.calm_down
      else
        busted(h)
      end
    end

    def busted(h, surrender = false)
      pbMessage(_INTL("{1}: You're under arrest!", h.data[:name])) unless surrender
      NetworkClient.send_msg({ action: "outlaw_busted", hunter: h.key.to_s, surrender: surrender })
      reset_all
    end

    #---------------------------------------------------------------------------
    # Their teams
    #---------------------------------------------------------------------------
    def team_level(key)
      top = $player.party.select { |p| p && !p.egg? }.map(&:level).max || 10
      (top + HUNTERS[key][:plus] + (key == :jenny ? [Outlaw.tier - 1, 0].max : 0)).clamp(5, 100)
    end

    def team_size(key)
      tier = Outlaw.tier
      return [2 + tier, 5].min if key == :jenny
      return tier >= 3 ? 6 : 5 if HUNTERS[key][:tier] == 2
      6
    end

    def make_trainer(key)
      d = HUNTERS[key]
      type = GameData::TrainerType.exists?(d[:type]) ? d[:type] : :POKEMONTRAINER_23
      trainer = NPCTrainer.new(d[:name], type)
      shown = d[:name]
      trainer.define_singleton_method(:full_name) { shown }
      level = team_level(key)
      rows = TEAMS[key]
      ace = rows.last
      pick = rows[0...-1].shuffle.first(team_size(key) - 1)
      trainer.party = (pick + [ace]).map { |row| build(row, level, trainer) }.compact
      trainer.lose_text = _INTL(d[:lose])
      trainer
    end

    def build(row, level, trainer)
      species, ability, nature, item, moves, evs = row
      return nil unless GameData::Species.exists?(species)
      sp = stage_for(species, level)
      pkmn = Pokemon.new(sp, level, trainer)
      data = pkmn.species_data
      can = (data.abilities + data.hidden_abilities).include?(ability)
      pkmn.ability = ability if can && GameData::Ability.exists?(ability)
      pkmn.nature = nature if GameData::Nature.exists?(nature)
      pkmn.item = item if GameData::Item.exists?(item)
      GameData::Stat.each_main do |st|
        pkmn.iv[st.id] = Pokemon::IV_STAT_LIMIT
        pkmn.ev[st.id] = 0
      end
      evs.each { |st| pkmn.ev[st] = Pokemon::EV_STAT_LIMIT }
      pkmn.ev[evs.include?(:HP) ? :DEFENSE : :HP] = 4
      known = moves.select { |m| GameData::Move.exists?(m) }
      unless known.empty?
        pkmn.forget_all_moves
        known.each { |m| pkmn.learn_move(m) }
      end
      pkmn.calc_stats
      pkmn
    end

    # a low-level team gets the earlier forms (Gible at 20, not Garchomp)
    def stage_for(species, level)
      data = GameData::Species.get(species)
      loop do
        prev = data.get_previous_species
        break if prev == data.species
        break if level >= evo_level(prev, data.species)
        data = GameData::Species.get(prev)
      end
      data.species
    end

    def evo_level(from, to)
      GameData::Species.get(from).get_evolutions(true).each do |evo|
        next unless evo[0] == to
        return evo[2] if evo[1].to_s.start_with?("Level") && evo[2].is_a?(Integer) && evo[2] > 1
      end
      GameData::Species.get(to).get_evolutions(true).empty? ? 30 : 18   # stones, trades, friendship
    rescue StandardError
      30
    end
  end
end

#===============================================================================
# One hunter, wherever they are in the world. Walks a route of nodes
# (OutlawWorld.route): on its own clock while no one can see them, as a
# body (OutlawHunter) on a map that's loaded. What they're doing (task):
#   :beat     Jenny's town streets
#   :track    searching where you were last seen (or heard of)
#   :cutoff / :sweep   working a town: its streets, and the houses (phase
#             :travel getting there, :streets, :house inside one, :leaving it)
#   :rest     beaten: off to a far town a while (Jenny: in a house)
#   :home     Jenny walking back to her town
#===============================================================================
class OutlawAgent
  attr_reader :key, :data, :home, :task, :town, :phase, :m, :x, :y, :pace_kind, :from_town
  attr_accessor :body

  def initialize(key, home = nil)
    @key = key
    @data = OutlawHunters::HUNTERS[key]
    @home = home
    @nodes = nil
    @leg = 0
    @leg_at = 0
    @pace_kind = :walk
    @checked = []
  end

  def now; System.uptime; end
  def elite?; @data[:elite]; end
  def retired?; @retired; end
  def resting?; @task == :rest; end
  def following?; !@follow.nil?; end
  def idle?; @task.nil? && !@retired; end
  def available?; !@retired && !resting? && !following? && !(@body && @body.chasing?); end
  def can_spot?; !@retired && !resting? && OutlawHunters.wanted_tier > 0; end
  def done?; @retired && @body.nil? && @follow.nil?; end

  # the news isn't about something they did themselves
  def by_news?(i); !i[:by].equal?(self); end

  def place(m, x, y)
    @m = m
    @x = x
    @y = y
    @nodes = nil
    @leg = 0
    @leg_at = now
  end

  def pace; OutlawHunters::PACE[@pace_kind]; end
  def next_node; @nodes && @nodes[@leg + 1]; end
  def at_goal?; @nodes.nil? || @leg >= @nodes.length - 1; end

  def leg_time(n)
    case n[:via]
    when nil then [n[:c], 0].max * pace
    when OutlawWorld::TRAIN then n[:c] * pace
    when OutlawWorld::FLY then n[:secs]
    else 0.35
    end
  end

  def sync_from_body
    return unless @body
    @m = @body.map_id
    @x = @body.x
    @y = @body.y
  end

  #-----------------------------------------------------------------------------
  # Getting about
  #-----------------------------------------------------------------------------
  # where a route starts: [[[map, spot, cost], ...], from_here?]
  def start_points
    if @body
      sync_from_body
      costs = OutlawHunters.spot_costs(@body.map, @x, @y)
      return [costs.map { |s, c| [@m, s, c] }, true] unless costs.empty?
    end
    s = OutlawWorld.spot_at(@m, @x, @y)
    return [[[@m, s, 0]], false] if s
    [OutlawWorld.starts_near(@m, @x, @y), true]
  end

  # off to map m (tile x, y if given; else wherever they come onto it)
  def go(m, x = nil, y = nil, kind = :walk)
    @pace_kind = kind
    t = now
    # along a street: straight from one spot to the next
    if !@body && @m == m && x
      a = OutlawWorld.spot_at(@m, @x, @y)
      b = OutlawWorld.spot_at(m, x, y)
      c = a && b ? OutlawWorld.cost(m, a, b) : -1
      if c >= 0
        @nodes = [{ m: m, x: @x, y: @y, c: 0, via: nil, dir: 0, spot: a },
                  { m: m, x: x, y: y, c: c, via: nil, dir: 0, spot: b }]
        @leg = 0
        @leg_at = t
        return true
      end
    end
    starts, here = start_points
    r = OutlawWorld.route(starts, m, x, y)
    return fly(m, x, y) unless r
    nodes = r[0]
    if here
      first = nodes[0]
      st = starts.find { |sm, s, _| sm == first[:m] && s == first[:spot] }
      first[:c] = st ? st[2] : (((first[:x] - @x).abs + (first[:y] - @y).abs) * OutlawWorld::EST).round
      nodes.unshift({ m: @m, x: @x, y: @y, c: 0, via: nil, dir: 0, spot: nil }) unless first[:x] == @x && first[:y] == @y && first[:m] == @m
    end
    @nodes = nodes
    @leg = 0
    @leg_at = t
    true
  end

  # no way there on foot (the elites; Jenny stays put): they Fly, out of
  # anyone's sight, and land a while later where no one's looking
  def fly(m, x, y)
    return false unless elite? && OutlawWorld.known?(m) && m != @m
    unless x
      b = OutlawWorld.beat(m)
      x, y = OutlawWorld.spot_xy(m, b.empty? ? 0 : b.first)
    end
    sync_from_body
    secs = rand(OutlawHunters::FLY_SECS[0]..OutlawHunters::FLY_SECS[1])
    @nodes = [{ m: @m, x: @x, y: @y, c: 0, via: nil, dir: 0, spot: nil },
              { m: m, x: x, y: y, c: 0, via: OutlawWorld::FLY, dir: 0, spot: nil, secs: secs }]
    @leg = 0
    @leg_at = now
    true
  end

  def update(t)
    return follow_update(t) if @follow
    sync_from_body if @body
    abstract_step(t) if !@body && @nodes
    return unless at_goal?
    return if @wait_until && t < @wait_until
    @wait_until = nil
    arrived(t)
  end

  # unseen: along the route by the clock
  def abstract_step(t)
    while (nxt = next_node)
      dt = leg_time(nxt)
      break if t < @leg_at + dt
      @leg_at += dt
      @leg += 1
      @m = nxt[:m]
      @x = nxt[:x]
      @y = nxt[:y]
    end
  end

  # their map's loaded: there they are, as far along as they've got
  def embody(map, t)
    return if @nodes && t < @leg_at   # still on the train / through the door
    x = @x
    y = @y
    nxt = next_node
    if nxt && !nxt[:via] && nxt[:m] == @m
      f = ((t - @leg_at) / [leg_time(nxt), 0.01].max).clamp(0.0, 1.0)
      path = OutlawHunters.find_path(map, @x, @y, nxt[:x], nxt[:y], OutlawHunters.door_tile?(@m, nxt[:x], nxt[:y]), nil, 4000)
      if path && !path.empty?
        tiles = OutlawHunters.walk_tiles(@x, @y, path)
        i = (f * tiles.length).floor - 1
        x, y = tiles[i] if i >= 0
      end
    end
    cur = @nodes ? @nodes[@leg] : nil
    if cur && cur[:via] == OutlawWorld::FLY && OutlawHunters.on_screen?(x, y, map)
      # landing: somewhere you're not looking (or wait till you look away)
      off = OutlawWorld.spots(@m).reject { |sx, sy| OutlawHunters.on_screen?(sx, sy, map) }
      return if off.empty?
      x, y = off.min_by { |sx, sy| (sx - x).abs + (sy - y).abs }
      @x = x
      @y = y
    end
    spot = OutlawHunters.free_near(map, x, y)
    return unless spot
    came_in = cur && cur[:via] == OutlawWorld::DOOR && t - @leg_at < 1.5 && x == @x && y == @y
    @body = OutlawHunter.new(self, map, *spot)
    @body.instance_variable_set(:@direction, 2)
    OutlawHunters.sfx("Door exit", map, *spot) if came_in
    sync_from_body
  end

  # off the screen: on by the clock from where they stood
  def unbody!
    b = @body
    return unless b
    sync_from_body
    goal = @nodes && !at_goal? ? @nodes.last : nil
    @nodes = nil unless goal && go(goal[:m], goal[:x], goal[:y], @pace_kind)
    @body = nil
    b.vanish
  end

  # the body got to the next node
  def reached_node(t)
    @leg += 1
    n = @nodes[@leg]
    @m = n[:m]
    @x = n[:x]
    @y = n[:y]
    @leg_at = t
  end

  # the body went through a door / over an edge / onto the train
  def crossed(nxt, t, gone)
    @leg += 1
    @m = nxt[:m]
    @x = nxt[:x]
    @y = nxt[:y]
    far = [OutlawWorld::TRAIN, OutlawWorld::FLY].include?(nxt[:via])
    @leg_at = t + (far ? leg_time(nxt) : (gone ? 0.35 : 0))
    if gone
      @body = nil
    else
      sync_from_body
    end
  end

  # chasing you through a door: they come out of it at `at`
  def follow!(om, ox, oy, arrive, at)
    @body&.vanish
    @body = nil
    @m = om
    @x = ox
    @y = oy
    @nodes = nil
    @follow = { m: arrive[0], x: arrive[1], y: arrive[2], at: at }
  end

  def follow_update(t)
    return if t < @follow[:at]
    f = @follow
    @follow = nil
    place(f[:m], f[:x], f[:y])
    map = OutlawHunters.loaded_map(f[:m])
    spot = map && OutlawHunters.showable? ? OutlawHunters.free_near(map, f[:x], f[:y]) : nil
    if spot
      @body = OutlawHunter.new(self, map, *spot)
      OutlawHunters.sfx("Door exit", map, *spot)
      @body.start_chase(false)
      sync_from_body
    else
      lost(f[:m], f[:x], f[:y])   # through the door, and you're gone
    end
  end

  #-----------------------------------------------------------------------------
  # What they do
  #-----------------------------------------------------------------------------
  def rand_in(r); rand(r[0]..r[1]); end

  def task_beat
    @task = :beat
    @town = @home
    @task_until = nil
    @checked = []
    if @m == @home
      @phase = :streets
      linger(now)
    else
      @phase = :travel
      go(@home, nil, nil, :walk) || (@phase = :streets)
    end
  end

  # where you were seen / heard of: hurry there and search round it
  def task_track(i)
    @task = :track
    @town = i[:m]
    @track_xy = i[:x] ? [i[:x], i[:y]] : nil
    @task_until = nil
    @checked = []
    @wait_until = nil
    @phase = :travel
    return true if go(i[:m], i[:x], i[:y], :hurry) || go(i[:m], nil, nil, :hurry)
    @task = nil
    @phase = nil
    @town = nil
    false
  end

  # off to work a town (its streets and houses)
  def task_town(town, kind, pace_kind)
    @from_town = @town if @town && @town != town
    @task = kind
    @town = town
    @track_xy = nil
    @task_until = nil
    @checked = []
    @wait_until = nil
    @phase = :travel
    return true if go(town, nil, nil, pace_kind)
    @task = nil
    @phase = nil
    @town = nil
    false
  end

  # beaten: a far town, out of the way a while
  def task_rest(secs)
    @task = :rest
    @rest_until = now + secs
    @wait_until = nil
    @phase = :travel
    @town = nil
    towns = OutlawHunters::TOWNS.select { |t| OutlawWorld.known?(t) && OutlawWorld.region(t) == OutlawWorld.region(@m) && t != @m }
    costs = towns.empty? ? {} : OutlawWorld.costs_to(start_points[0], towns)
    far = costs.keys.sort_by { |t| -costs[t] }.first(3).sample
    return if far && go(far, nil, nil, :walk)
    @phase = :resting
    @wait_until = @rest_until
  end

  # a beaten Jenny (and her partner): inside a house till `till`
  def lay_low(till)
    @task = :rest
    @rest_until = till
    @wait_until = nil
    @phase = :travel
    door = OutlawWorld.house_doors(@home).sample
    return if door && go(door[1], *OutlawWorld.spot_xy(door[1], OutlawWorld.look(door[1])), :walk)
    @phase = :resting
    @wait_until = till
  end

  # no bounty any more: elites head off, Jenny goes back to her beat
  def retire!
    return if @retired
    @retired = true
    @follow = nil
    @body&.calm_down
    if elite?
      @task = nil
      @phase = nil
      town = OutlawHunters::TOWNS.select { |t| OutlawWorld.known?(t) && t != @m }.sample
      go(town, nil, nil, :walk) if town
    end
  end

  # gave up on you (or came through a door and you'd gone)
  def lost(m, x, y)
    OutlawHunters.lost_sight(self, m, x, y)
    if elite?
      task_track({ m: m, x: x, y: y })
    else
      @m == @home ? task_beat : (@task = :home; go(@home, nil, nil, :walk) || task_beat)
    end
  end

  def linger(t, range = [0.8, 2.5])
    @wait_until = t + rand(range[0]..range[1])
    @lingered = true
  end

  def arrived(t)
    if @retired
      @nodes = nil
      return unless @key == :jenny
    end
    case @task
    when :beat, :cutoff, :sweep, :track then work(t)
    when :rest
      if @phase == :travel
        @phase = :resting
        @wait_until = @rest_until
      elsif t >= (@rest_until || 0)
        @task = nil
        @phase = nil
        task_beat if @key == :jenny
      end
    when :home
      task_beat
    when nil
      task_beat if @key == :jenny
    end
  end

  def work(t)
    case @phase
    when :travel
      @phase = :streets
      unless @task == :beat
        @task_until = t + rand_in(@task == :track ? OutlawHunters::TRACK_TIME : OutlawHunters::SEARCH_TIME)
        OutlawHunters.swept!(@town) if elite?
      end
      linger(t)
    when :streets
      return finish(t) if @task_until && t >= @task_until
      if @lingered
        @lingered = false
        next_walk(t)
      else
        linger(t)
      end
    when :house
      if @lingered
        @lingered = false
        @phase = :leaving
        go(@town, nil, nil, :walk) || (@phase = :streets)
      else
        linger(t, OutlawHunters::INSIDE_TIME)
      end
    when :leaving
      @phase = :streets
      linger(t)
    else
      @phase = :streets
    end
  end

  def finish(_t)
    @from_town = @town
    if @key == :jenny
      task_beat
    else
      @task = nil
      @phase = nil
    end
  end

  def next_walk(t)
    if elite?
      door = pick_door
      if door && rand(100) < (@task == :track ? OutlawHunters::NEAR_HOUSE : OutlawHunters::HOUSE_CHANCE)
        @checked << door[0]
        look = OutlawWorld.look(door[1])
        if look >= 0 && go(door[1], *OutlawWorld.spot_xy(door[1], look), :walk)
          @phase = :house
          return
        end
      end
    end
    spot = pick_street_spot
    return linger(t) unless spot && go(@town, spot[0], spot[1], @task == :track ? :hurry : :walk)
  end

  # a door on this street they haven't looked behind yet (searching: near
  # where you were seen)
  def pick_door
    doors = OutlawWorld.house_doors(@town).reject { |d| @checked.include?(d[0]) }
    if @track_xy
      doors = doors.select do |d|
        dx, dy = OutlawWorld.spot_xy(@town, d[0])
        (dx - @track_xy[0]).abs + (dy - @track_xy[1]).abs <= 14
      end
    end
    doors.sample
  end

  def pick_street_spot
    s = OutlawWorld.spots(@town)
    list = OutlawWorld.beat(@town)
    if @track_xy || list.empty?
      ref = @track_xy || [@x, @y]
      list = s.each_index.select { |i| (s[i][0] - ref[0]).abs + (s[i][1] - ref[1]).abs <= 22 }
      list = s.each_index.to_a if list.empty?
    end
    list = list.reject { |i| s[i] == [@x, @y] } if list.length > 1
    i = list.sample
    i ? s[i] : nil
  end
end

#===============================================================================
# A hunter you can see: walks the real tiles of a loaded map
#===============================================================================
class OutlawHunter < Game_Character
  DIRS = OutlawHunters::DIRS
  STEP = OutlawHunters::STEP

  attr_reader :key, :data, :agent

  def initialize(agent, map, x, y)
    super(map)
    @agent = agent
    @key = agent.key
    @data = agent.data
    @character_name = @data[:charset]
    @walk_anime = true
    @through = false
    moveto(x, y)
    @direction = DIRS.sample
    self.move_speed = @data[:patrol]
    @mode = :plan
    @seen_at = -999
    @last_seen = nil
    @next_act = System.uptime + rand(0.2..0.6)
    @sprite = Sprite_Character.new(Spriteset_Map.viewport, self) if Spriteset_Map.viewport
    @gone = false
  end

  def check_event_trigger_after_turning; end
  def check_event_trigger_touch(_dir); end
  def name; ""; end
  def map_id; @map.map_id; end

  def gone?; @gone; end
  def chasing?; @mode == :chase || @mode == :search; end
  def saw_recently?(secs); System.uptime - @seen_at < secs; end

  def vanish
    @gone = true
    dispose
  end

  def dispose
    @sprite&.dispose
    @sprite = nil
  end

  def refresh
    return if @gone
    update
    @sprite&.update
  end

  # stop chasing (beaten, no bounty any more): back to their own business
  def calm_down
    @mode = :plan
    @route = nil
    @pounce_at = nil
  end

  def player_xy; OutlawHunters.player_in(self.map); end
  def on_screen?; OutlawHunters.body_on_screen?(self); end

  def face_player
    p = player_xy
    turn_to(*p) if p
  end

  def turn_to(px, py)
    dx = px - @x
    dy = py - @y
    return if dx == 0 && dy == 0
    @direction = dx.abs > dy.abs ? (dx > 0 ? 6 : 4) : (dy > 0 ? 2 : 8)
  end

  # Game_Character#passable?, but for this map's tiles (and you, wherever you are)
  def passable?(x, y, d, _strict = false)
    nx = x + (d == 6 ? 1 : d == 4 ? -1 : 0)
    ny = y + (d == 2 ? 1 : d == 8 ? -1 : 0)
    return false unless self.map.valid?(nx, ny)
    return true if @through
    if d == 0
      return false unless OutlawHunters.standable?(self.map, nx, ny)
    else
      return false unless OutlawHunters.tile_ok?(self.map, nx, ny)
      return false unless OutlawHunters.walk_ok?(self.map, x, y, d) && OutlawHunters.walk_ok?(self.map, nx, ny, 10 - d)
    end
    OutlawHunters.occupant(self.map, nx, ny, self).nil?
  end

  def secs_per_tile
    2.0 / (2**chase_speed)
  end

  # walk 3, running shoes 4, faster shoes 4.5 (Game_Player): Jenny 3.5 (you can
  # outrun her in running shoes, just), Cynthia/Lance 4, Red/Wes 4.5
  def chase_speed
    @data[:chase] || 4
  end

  #-----------------------------------------------------------------------------
  # Sight: a cone the way they face, blocked by solid things
  #-----------------------------------------------------------------------------
  def sees_player?
    p = player_xy
    return false unless p
    px, py = p
    dx = px - @x
    dy = py - @y
    dist = dx.abs + dy.abs
    return false if dist == 0
    sight = @data[:sight]
    if chasing?
      return false if dist > sight + 2   # on your trail: they look all round
    else
      fwd, side = case @direction
                  when 2 then [dy, dx]
                  when 8 then [-dy, dx]
                  when 4 then [-dx, dy]
                  else        [dx, dy]
                  end
      return false if fwd < 1 || fwd > sight
      return false if side.abs > (fwd + (@data[:elite] ? 1 : 0)) / 2
    end
    return false if dist >= 3 && in_grass? && !chasing?
    clear_line?(@x, @y, px, py)
  end

  def in_grass?
    $game_map.terrain_tag($game_player.x, $game_player.y).shows_grass_rustle
  rescue StandardError
    false
  end

  # every tile strictly between them is open (water counts: you can see over
  # it; past this map's edge, the next map: open)
  def clear_line?(x0, y0, x1, y1)
    dx = (x1 - x0).abs
    dy = -(y1 - y0).abs
    sx = x0 < x1 ? 1 : -1
    sy = y0 < y1 ? 1 : -1
    err = dx + dy
    x = x0
    y = y0
    loop do
      e2 = 2 * err
      if e2 >= dy
        err += dy
        x += sx
      end
      if e2 <= dx
        err += dx
        y += sy
      end
      break if x == x1 && y == y1
      return false unless see_through?(x, y)
    end
    true
  end

  def see_through?(x, y)
    m = self.map
    return true unless m.valid?(x, y)
    return false if m.events.values.any? do |e|
      e.at_coordinate?(x, y) && !e.through && (e.character_name != "" || e.tile_id > 0)
    end
    return true if m.terrain_tag(x, y).can_surf
    DIRS.any? { |d| OutlawHunters.walk_ok?(m, x, y, d) }
  end

  #-----------------------------------------------------------------------------
  # Each frame, when they aren't mid-step
  #-----------------------------------------------------------------------------
  def think
    return if @gone || moving? || jumping?
    @through = false
    t = System.uptime
    if @agent.can_spot? && sees_player?
      start_chase(true) unless chasing?
      @mode = :chase
      @seen_at = t
      @last_seen = player_xy
    end
    case @mode
    when :chase  then chase_step(t)
    when :search then search_step(t)
    else plan_step(t)
    end
  end

  def start_chase(alarm = true)
    @mode = :chase
    @seen_at = System.uptime
    @last_seen = player_xy
    @route = nil
    return unless alarm
    self.animation_id = Settings::EXCLAMATION_ANIMATION_ID
    pbSEPlay("Exclaim") rescue nil
    face_player
    # a beat (10-20 frames) between the "!" and the run: they hold still,
    # you get a moment to turn and flee
    lo, hi = OutlawHunters::POUNCE
    @pounce_at = System.uptime + (rand(lo..hi) / 60.0)
    OutlawHunters.sighted(@agent, map_id, *@last_seen) if @last_seen
  end

  def pouncing?; @pounce_at && System.uptime < @pounce_at; end

  #-----------------------------------------------------------------------------
  # Following their route
  #-----------------------------------------------------------------------------
  def plan_step(t)
    return if t < @next_act
    nxt = @agent.next_node
    return look_round(t) unless nxt
    return cross(nxt, t) if nxt[:via]
    self.move_speed = OutlawHunters::BODY_SPEED[@agent.pace_kind] || @data[:patrol]
    door = OutlawHunters.door_tile?(nxt[:m], nxt[:x], nxt[:y])
    if reached?(nxt, door)
      turn_to(nxt[:x], nxt[:y]) if door
      @route = nil
      @stuck_since = nil
      @agent.reached_node(t)
      return
    end
    if @route.nil? || @route_goal != [nxt[:x], nxt[:y]]
      @route = OutlawHunters.find_path(self.map, @x, @y, nxt[:x], nxt[:y], door, self)
      @route_goal = [nxt[:x], nxt[:y]]
      return stuck(t, nxt, door) unless @route && !@route.empty?
    end
    if do_step(*@route.first)
      @route.shift
      @blocked = 0
      @stuck_since = nil
    else
      @blocked = (@blocked || 0) + 1
      @next_act = t + 0.35
      @route = nil if @blocked >= 3
      stuck(t, nxt, door) if @blocked >= 3
    end
  end

  def reached?(n, door)
    d = (@x - n[:x]).abs + (@y - n[:y]).abs
    door ? d <= 1 : d == 0
  end

  # no way through (someone in the way, the way's shut): out of your sight
  # they get there anyway; in it, they mill about and try again
  def stuck(t, nxt, door)
    @stuck_since ||= t
    if !on_screen? && t - @stuck_since > 1.5
      spot = door ? nil : OutlawHunters.free_near(self.map, nxt[:x], nxt[:y])
      moveto(*spot) if spot
      @route = nil
      @stuck_since = nil
      @agent.reached_node(t)
      return
    end
    @next_act = t + rand(0.5..1.0)
    d = DIRS.sample
    passable?(@x, @y, d) && rand(2) == 0 ? move_generic(d) : (@direction = d)
  end

  def look_round(t)
    return if t < (@next_look || 0)
    @next_look = t + rand(0.8..2.2)
    @direction = DIRS.sample if rand(3) == 0
  end

  # through a door, over a map edge, onto the train
  def cross(nxt, t)
    case nxt[:via]
    when OutlawWorld::DOOR
      sound = OutlawWorld.outdoor?(map_id) ? "Door enter" : "Door exit"
      OutlawHunters.sfx(sound, self.map, @x, @y)
      @agent.crossed(nxt, t, true)
      vanish
    when OutlawWorld::EDGE
      dest = OutlawHunters.loaded_map(nxt[:m])
      if dest && cross_edge(dest, nxt[:x], nxt[:y], nxt[:dir])
        @agent.crossed(nxt, t, false)
      elsif !on_screen?
        @agent.crossed(nxt, t, true)
        vanish
      else
        @next_act = t + 0.5   # (the next map's still loading)
      end
    else   # the train: they wait for it till no one's looking
      if on_screen?
        look_round(t)
      else
        @agent.crossed(nxt, t, true)
        vanish
      end
    end
  end

  # one step onto the next map (it's loaded, drawn next to this one): they
  # walk on over the seam
  def cross_edge(dest, nx, ny, d)
    return false unless OutlawWorld.known?(dest.map_id) && dest.valid?(nx, ny)
    return false unless OutlawHunters.occupant(dest, nx, ny, self).nil?
    dx, dy = STEP[d]
    @map = dest
    @move_initial_x = nx - dx
    @move_initial_y = ny - dy
    @x = nx
    @y = ny
    @real_x = @move_initial_x * Game_Map::REAL_RES_X
    @real_y = @move_initial_y * Game_Map::REAL_RES_Y
    @move_timer = 0.0
    @direction = d
    @route = nil
    true
  end

  # one step: walk, hop a ledge, or squeeze past someone in the way
  def do_step(dir, how = :walk)
    ox = @x
    oy = @y
    case how
    when :jump
      dx, dy = STEP[dir]
      @direction = dir
      jump(dx * 2, dy * 2)
      OutlawHunters.sfx("Player jump", self.map, @x, @y) if @x != ox || @y != oy
    when :through
      return false unless OutlawHunters.occupant(self.map, ox + STEP[dir][0], oy + STEP[dir][1], self) == :event
      @through = true
      move_generic(dir)
    else
      move_generic(dir)
      # a following Pokémon in the way (yours, made solid by Following
      # Pokémon EX): they walk right through it
      if @x == ox && @y == oy && OutlawHunters.follower_at?(self.map, ox + STEP[dir][0], oy + STEP[dir][1])
        @through = true
        move_generic(dir)
        @through = false
      end
    end
    @x != ox || @y != oy
  end

  #-----------------------------------------------------------------------------
  # Chasing
  #-----------------------------------------------------------------------------
  def chase_step(t)
    if pouncing?
      face_player
      return
    end
    if t - @seen_at > 0.3 && !sees_player?
      # out of sight: to where they last saw you
      @mode = :search
      @look_until = nil
      return
    end
    self.move_speed = chase_speed
    p = player_xy
    return give_up unless p
    if self.map.valid?(*p)
      path = OutlawHunters.find_path(self.map, @x, @y, p[0], p[1], true, self, 1500)
      if path && !path.empty?
        do_step(*path.first)
      else
        step_toward(*p)
      end
    else
      toward_edge(p)
    end
  end

  # you're over the map edge: to it, and across
  def toward_edge(p)
    w = self.map.width
    h = self.map.height
    d = p[0] < 0 ? 4 : p[0] >= w ? 6 : p[1] < 0 ? 8 : 2
    tx = p[0].clamp(0, w - 1)
    ty = p[1].clamp(0, h - 1)
    on_edge = (d == 4 && @x == 0) || (d == 6 && @x == w - 1) || (d == 8 && @y == 0) || (d == 2 && @y == h - 1)
    if on_edge
      dx, dy = STEP[d]
      dest = $map_factory.getRealTilePos(map_id, @x + dx, @y + dy) rescue nil
      if dest && !OutlawHunters::NO_MAPS.include?(dest[0])
        bm = OutlawHunters.loaded_map(dest[0])
        return if bm && OutlawHunters.standable?(bm, dest[1], dest[2]) && cross_edge(bm, dest[1], dest[2], d)
      end
    end
    path = OutlawHunters.find_path(self.map, @x, @y, tx, ty, false, self, 1500)
    if path && !path.empty?
      do_step(*path.first)
    else
      step_toward(tx, ty)
    end
  end

  def step_toward(px, py)
    dx = px - @x
    dy = py - @y
    first = dx.abs > dy.abs ? (dx > 0 ? 6 : 4) : (dy > 0 ? 2 : 8)
    second = dx.abs > dy.abs ? (dy > 0 ? 2 : 8) : (dx > 0 ? 6 : 4)
    return if do_step(first)
    do_step(second) if (dx != 0 && dy != 0)
  end

  def search_step(t)
    if t - @seen_at > OutlawHunters::GIVE_UP[@data[:elite] ? true : false]
      give_up
      return
    end
    self.move_speed = chase_speed
    if @last_seen && [@x, @y] != @last_seen && self.map.valid?(*@last_seen)
      path = OutlawHunters.find_path(self.map, @x, @y, @last_seen[0], @last_seen[1], false, self, 1500)
      if path && !path.empty? && do_step(*path.first)
        return
      end
      @last_seen = nil
    end
    # there: look around
    @look_until ||= t + OutlawHunters::LOOK_AROUND
    if t > (@next_look || 0)
      @direction = DIRS.sample
      @next_look = t + 0.6
    end
    give_up if t > @look_until
  end

  def give_up
    seen = @last_seen || [@x, @y]
    @mode = :plan
    @route = nil
    self.move_speed = @data[:patrol]
    @agent.lost(map_id, *seen)
  end

  # next to you, in the chase, after their beat
  def arrest?
    return false if @gone || @mode != :chase || moving? || $game_player.moving? || pouncing?
    return false unless @agent.can_spot?
    p = player_xy
    return false unless p
    (@x - p[0]).abs + (@y - p[1]).abs <= 1
  end
end

EventHandlers.add(:on_frame_update, :outlaw_hunters, proc { OutlawHunters.tick })
