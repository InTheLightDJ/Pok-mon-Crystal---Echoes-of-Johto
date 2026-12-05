#==============================================================================
# Footprints
#
# Very rarely (1 in SPAWN_CHANCE map entries) a footprint appears somewhere on
# the map: on a grass tile (tile 386 -> FP_GRASS) or a dirt path tile (389 ->
# FP_PATH), the same two tiles Blood Groudon's scars use. Only on the Johto
# tileset, only in the day (the morning / night swap takes it away), and only
# while the tileset picture has the footprint tiles (PICTURES: the day sheets
# with them in row 24, the last two squares).
#
# It's the footprint of a random non-legendary Pokémon of any generation
# (one with a Graphics/Pokemon/Footprints picture). Rarely (1 in
# SHADOW_CHANCE) a Shadow Pokémon's (<SPECIES> SHADOW.png, never Shadow
# Lugia); on a holiday mostly (EVENT_CHANCE %) that holiday's event Pokémon.
#
# Standing on it (or facing it) and pressing Use shows a Pokédex page for it:
# a silhouette, its footprint, types, size, category and entry, but no name
# or number (the family's names in the entry are hidden). No message, no
# prompt. Reading it starts a catch combo of CHAIN_START on that family
# (002_Chaining), so the chain's species nudge brings it out in the grass;
# while that chain lasts, any of the family that spawns comes out as the
# footprint's own Pokémon, and the first one met has its Shadow / holiday look
# (catchable).
#
# Debug menu > Field options > "Make a footprint here" for testing.
#==============================================================================
module Footprints
  TILESET_ID   = 1                       # Johto (2 / 3 are its morning / night)
  GRASS        = 386
  PATH         = 389
  FP_GRASS     = 574                     # row 24, the 2nd-last square
  FP_PATH      = 575                     # row 24, the last square
  # tileset pictures (lower case) that have the footprint tiles
  PICTURES     = ["gsc overworld johto day summer", "gsc overworld johto day fall",
                  "gsc overworld johto day winter"]
  SPAWN_CHANCE = 80                      # 1 in this many map entries
  SHADOW_CHANCE = 30                     # 1 in this many footprints is a Shadow Pokémon's
  EVENT_CHANCE = 60                      # % of footprints on a holiday that are its event Pokémon's
  CHAIN_START  = 2

  # the same as the server's (handlers/scavenger_hunt.js SHADOW_SPECIES)
  SHADOW_SPECIES = [:ABOMASNOW, :ABRA, :ABSOL, :ALAKAZAM, :AMPHAROS, :ARCANINE, :BEAUTIFLY, :BELLOSSOM,
                    :BLAZIKEN, :BLISSEY, :BUZZWOLE, :CELEBI, :CLOYSTER, :CORSOLA, :CRADILY, :DEOXYS,
                    :DITTO, :DRAGONITE, :DUSKNOIR, :DUSTOX, :ELECTIVIRE, :FLYGON, :GRENINJA, :GYARADOS,
                    :LOTAD, :LUCARIO, :LUNATONE, :MOLTRES, :PONYTA, :SABLEYE, :SALAZZLE, :SERPERIOR,
                    :SMEARGLE, :SOLROCK, :SPIRITOMB, :STARMIE, :TANGELA, :TAUROS, :TENTACRUEL, :TSAREENA,
                    :TYPHLOSION, :TYRANITAR, :UMBREON, :URSARING, :VAPOREON, :VENOMOTH, :VENUSAUR, :VICTREEBEL,
                    :VILEPLUME, :VIVILLON, :WEAVILE, :WEEZING, :WIGGLYTUFF, :WOBBUFFET, :XATU, :YANMA,
                    :ZANGOOSE, :ZAPDOS]
  # the server's holiday Pokémon (handlers/scavenger_hunt.js HOLIDAYS): Graphics/Pokemon/<SPECIES> <LOOK>.png
  HOLIDAY_SPECIES = {
    "HALLOWEEN"    => [:DUSKNOIR, :EXPLOUD, :MEOWSCARADA],
    "THANKSGIVING" => [:GARDEVOIR, :GLACEON, :SUDOWOODO, :SUNFLORA, :TORTERRA],
    "EASTER"       => [:GARDEVOIR, :LOPUNNY, :TOGETIC],
    "CHRISTMAS"    => [:ELECTRODE, :FROSLASS, :SUDOWOODO]
  }
  HOLIDAY_NAMES = { "HALLOWEEN" => "Halloween {1}", "THANKSGIVING" => "Thanksgiving {1}",
                    "EASTER" => "Easter {1}", "CHRISTMAS" => "Christmas {1}" }
  SILHOUETTE        = [0, 0, 0]
  SHADOW_SILHOUETTE = [72, 24, 96]

  @pool      = nil     # species with a footprint picture, not legendary/mythical
  @installed = false
  @pending   = nil     # trail species of the instant encounter being made

  module_function

  #----------------------------------------------------------------------------
  # Where and when
  #----------------------------------------------------------------------------
  def spot; $PokemonGlobal&.footprint_spot; end

  def loaded_maps
    maps = $map_factory ? $map_factory.maps.compact : []
    maps << $game_map if $game_map && !maps.include?($game_map)
    maps
  end

  def loaded_map(map_id)
    loaded_maps.find { |m| m.map_id == map_id }
  end

  # day on the Johto tileset (the morning / night swap gives it another id)
  def daytime?(map)
    map.tileset_id == TILESET_ID && map.getTilesetID(map.tileset_id) == TILESET_ID
  rescue StandardError
    false
  end

  # daytime, and the picture has the footprint tiles
  def showable?(map)
    daytime?(map) && PICTURES.include?(map.tileset_name.to_s.downcase)
  end

  # the footprint tiles walk like the grass / path they stand in for
  def patch_tiles(map = nil)
    tables = []
    [TILESET_ID, 2, 3].each do |id|
      ts = $data_tilesets && $data_tilesets[id]
      tables << [ts.passages, ts.priorities, ts.terrain_tags] if ts
    end
    if map
      tables << [:@passages, :@priorities, :@terrain_tags].map { |iv| map.instance_variable_get(iv) }
    end
    tables.each do |list|
      list.each do |t|
        next unless t
        t[FP_GRASS] = t[GRASS]
        t[FP_PATH]  = t[PATH]
      end
    end
  end

  def candidates(map)
    data = map.data
    taken = {}
    map.events.each_value { |e| taken[[e.x, e.y]] = true }
    taken[[$game_player.x, $game_player.y]] = true if $game_player && map == $game_map
    out = []
    map.height.times do |y|
      map.width.times do |x|
        t = data[x, y, 0]
        next unless t == GRASS || t == PATH
        next if data[x, y, 1] != 0 || data[x, y, 2] != 0
        next if taken[[x, y]]
        out << [x, y, t]
      end
    end
    out
  end

  #----------------------------------------------------------------------------
  # Whose footprint
  #----------------------------------------------------------------------------
  def special?(sp)
    sp.has_flag?("Legendary") || sp.has_flag?("Mythical") || sp.has_flag?("UltraBeast")
  end

  def pool
    return @pool if @pool
    @pool = []
    GameData::Species.each_species do |sp|
      next if special?(sp)
      next if sp.species.to_s[/\A(BLOOD|SHADOW|BLACKTOSE)/]
      @pool << sp.species if GameData::Species.footprint_filename(sp.species)
    end
    @pool
  end

  def shadow_pool
    SHADOW_SPECIES.select do |s|
      sp = GameData::Species.try_get(s)
      sp && !special?(sp) && pbResolveBitmap("Graphics/Pokemon/#{s} SHADOW")
    end
  end

  # [month, day] of Easter Sunday (anonymous Gregorian algorithm)
  def easter(y)
    a = y % 19; b = y / 100; c = y % 100
    d = b / 4; e = b % 4; f = (b + 8) / 25
    g = (b - f + 1) / 3; h = (19 * a + b - d - g + 15) % 30
    i = c / 4; k = c % 4; l = (32 + 2 * e + 2 * i - h - k) % 7
    m = (a + 11 * h + 22 * l) / 451
    [(h + l - 7 * m + 114) / 31, ((h + l - 7 * m + 114) % 31) + 1]
  end

  # today's holiday look ("CHRISTMAS"...) on the PC clock, or nil
  def holiday(time = Time.now)
    mo, d = time.month, time.day
    return "HALLOWEEN" if mo == 10 && d == 31
    return "CHRISTMAS" if mo == 12 && d == 25
    return "THANKSGIVING" if mo == 11 && time.wday == 4 && (22..28).cover?(d)
    return "EASTER" if [mo, d] == easter(time.year)
    nil
  end

  # [[species, look, kind], ...] of today's event Pokémon (kind :event or
  # :costume, Halloween Spawns' costumes)
  def event_pool
    look = holiday or return []
    out = (HOLIDAY_SPECIES[look] || []).select { |s|
      GameData::Species.exists?(s) && pbResolveBitmap("Graphics/Pokemon/#{s} #{look}")
    }.map { |s| [s, look, :event] }
    if look == "HALLOWEEN" && defined?(HalloweenSpawns)
      HalloweenSpawns::SPECIES.each do |s|
        next unless GameData::Species.exists?(s) && pbResolveBitmap("Graphics/Pokemon/#{s}#{HalloweenSpawns::SUFFIX}")
        out << [s, nil, :costume]
      end
    end
    out
  end

  # [species, look, kind]
  def pick_owner
    events = event_pool
    return events.sample if !events.empty? && rand(100) < EVENT_CHANCE
    if rand(SHADOW_CHANCE) == 0
      shadows = shadow_pool
      return [shadows.sample, "SHADOW", :shadow] unless shadows.empty?
    end
    sp = pool.sample
    sp ? [sp, nil, :normal] : nil
  end

  #----------------------------------------------------------------------------
  # Putting one down / taking it away
  #----------------------------------------------------------------------------
  def place(map = $game_map, owner = nil, at = nil)
    return false unless map && showable?(map) && $PokemonGlobal
    remove
    owner ||= pick_owner or return false
    if at
      t = map.data[at[0], at[1], 0]
      return false unless t == GRASS || t == PATH
      x, y = at
    else
      list = candidates(map)
      return false if list.empty?
      x, y, t = list.sample
    end
    patch_tiles(map)
    tile = (t == GRASS) ? FP_GRASS : FP_PATH
    map.data[x, y, 0] = tile
    $PokemonGlobal.footprint_spot = { map_id: map.map_id, x: x, y: y, orig: t, tile: tile,
                                      species: owner[0], look: owner[1], kind: owner[2] }
    true
  end

  def remove
    s = spot or return
    map = loaded_map(s[:map_id])
    map.data[s[:x], s[:y], 0] = s[:orig] if map && map.data[s[:x], s[:y], 0] == s[:tile]
    $PokemonGlobal.footprint_spot = nil
  end

  # it stays only on the map the player is on, in the day
  def check(map_check = true)
    s = spot or return
    map = loaded_map(s[:map_id])
    if !map || map.data[s[:x], s[:y], 0] != s[:tile]
      $PokemonGlobal.footprint_spot = nil   # the map was loaded fresh: it's gone already
    elsif (map_check && map != $game_map) || !daytime?(map)
      remove
    else
      patch_tiles(map)
    end
  end

  def entered_map
    check
    return if spot || !$game_map || !showable?($game_map)
    place($game_map) if rand(SPAWN_CHANCE) == 0
  end

  #----------------------------------------------------------------------------
  # Reading it
  #----------------------------------------------------------------------------
  def here?
    s = spot or return false
    return false unless $game_map && s[:map_id] == $game_map.map_id
    return true if $game_player.x == s[:x] && $game_player.y == s[:y]
    fx, fy = $game_player.front_xy rescue [nil, nil]
    fx == s[:x] && fy == s[:y]
  end

  def family_of(species)
    defined?(baby_family_of) ? baby_family_of(species) : GameData::Species.get(species).get_baby_species
  rescue StandardError
    species
  end

  def examine
    s = spot.dup
    pbPlayDecisionSE
    FootprintDexScene.new(s).main
    start_trail(s)
  end

  # the chain toward it (002_Chaining's catch combo)
  def start_trail(s)
    fam = family_of(s[:species])
    combo = $game_temp.catch_combo
    $game_temp.catch_combo = [CHAIN_START, fam] unless combo && combo[1] == fam && combo[0] >= CHAIN_START
    old = $game_temp.footprint_trail
    look_left = old && old[:species] == s[:species] && old[:kind] == s[:kind] ? old[:look_left] : true
    $game_temp.footprint_trail = { species: s[:species], look: s[:look], kind: s[:kind],
                                   family: fam, look_left: look_left }
  end

  # the trail, while the chain is still on its family
  def trail
    t = $game_temp&.footprint_trail or return nil
    combo = $game_temp.catch_combo
    return nil unless combo && combo[1] == t[:family] && combo[0] > 0
    t
  end

  def on_trail?(species)
    t = trail
    t && family_of(species) == t[:family]
  end

  def player_level
    lv = $player&.party&.map(&:level)&.max
    lv || 5
  end

  # the level for the footprint's Pokémon from one rolled at `level`
  def trail_level(species, level)
    need = defined?(min_level_to_be) ? (min_level_to_be(species, level) rescue level) : level
    [[need, level].max, [player_level, level].max].min
  end

  # make a Pokémon of the trail's family into the footprint's own
  def convert(pkmn)
    t = trail or return
    return unless family_of(pkmn.species) == t[:family]
    if pkmn.species != t[:species]
      lv = trail_level(t[:species], pkmn.level)
      pkmn.species = t[:species]
      pkmn.level = lv
      pkmn.calc_stats
      pkmn.reset_moves
    end
    pkmn.footprint_find = true
    dress(pkmn, t)
  end

  # its Shadow / holiday look, for the first one met
  def dress(pkmn, t)
    return unless t[:look_left] && t[:kind] != :normal
    case t[:kind]
    when :shadow
      pkmn.event_look = "SHADOW"
      pkmn.name = _INTL("Shadow {1}", pkmn.speciesName)
    when :event
      pkmn.event_look = t[:look]
      fmt = HOLIDAY_NAMES[t[:look]]
      pkmn.name = _INTL(fmt, pkmn.speciesName) if fmt
    when :costume
      pkmn.halloween = true
    end
  end

  # a battle with footprint finds in it started
  def met(foes)
    t = $game_temp&.footprint_trail or return
    t[:look_left] = false if foes.any? { |p| p.species == t[:species] }
  end

  class << self
    attr_accessor :pending
  end

  #----------------------------------------------------------------------------
  # Hooks on other plugins, once they've all loaded
  #----------------------------------------------------------------------------
  def install
    return if @installed
    @installed = true
    Battle.prepend(FootprintBattle)
    ScavengerHunt.singleton_class.prepend(FootprintScavengerSkip) if defined?(ScavengerHunt)
  end
end

class PokemonGlobalMetadata
  attr_accessor :footprint_spot   # { map_id:, x:, y:, orig:, tile:, species:, look:, kind: }
end

class Game_Temp
  attr_accessor :footprint_trail  # the footprint read last (see Footprints.start_trail)
end

class Pokemon
  attr_accessor :footprint_find   # a footprint's Pokémon (its look doesn't stop Poké Balls)
  attr_accessor :event_look unless method_defined?(:event_look)
  attr_accessor :halloween unless method_defined?(:halloween)
end

#------------------------------------------------------------------------------
# A footprint's Shadow Pokémon can be caught, and isn't a Scavenger Hunt find
#------------------------------------------------------------------------------
module FootprintBattle
  def initialize(scene, p1, p2, player, opponent)
    super
    return if opponent
    foes = Array(p2).compact.select { |p| p.is_a?(Pokemon) }
    finds = foes.select(&:footprint_find)
    return if finds.empty?
    Footprints.met(finds)
    # Scavenger Hunt stops Poké Balls for any Shadow look: not for a footprint's
    return unless finds.any? { |p| p.event_look == "SHADOW" }
    hunt_shadow = foes.any? { |p| !p.footprint_find && p.event_look == "SHADOW" }
    @disablePokeBalls = false unless hunt_shadow
  end
end

module FootprintScavengerSkip
  def battle_started(foes)
    super(Array(foes).reject { |p| p.respond_to?(:footprint_find) && p.footprint_find })
  end
end

#------------------------------------------------------------------------------
# The trail: spawns of its family come out as the footprint's Pokémon
#------------------------------------------------------------------------------
# overworld spawns (after 002_Chaining's nudge has had its say)
alias footprints_pbPlaceEncounter pbPlaceEncounter
def pbPlaceEncounter(x, y, pokemon)
  Footprints.convert(pokemon) if pokemon.is_a?(Pokemon) && !$PokemonGlobal.roamEncounter
  footprints_pbPlaceEncounter(x, y, pokemon)
end

# instant (step-on) encounters: the chain's nudge only works on spawns, so
# give these the same pull
EventHandlers.add(:on_wild_species_chosen, :footprints,
  proc { |encounter|
    Footprints.pending = nil
    next unless encounter.is_a?(Array) && encounter[0]
    next if $PokemonGlobal.creatingSpawningPokemon || $PokemonGlobal.roamEncounter
    next if pbInBugContest? || pbInSafari?
    t = Footprints.trail or next
    unless Footprints.on_trail?(encounter[0])
      len = $game_temp.catch_combo[0]
      nudge = defined?(ChainSettings) ? ChainSettings::SAME_SPECIES_NUDGE : { low: 0.10, mid: 0.20, high: 0.50 }
      chance = (len > 10) ? nudge[:high] : (len == 10) ? nudge[:mid] : nudge[:low]
      next if rand >= chance
    end
    encounter[1] = Footprints.trail_level(t[:species], encounter[1].to_i) if encounter[0] != t[:species]
    encounter[0] = t[:species]
    Footprints.pending = t[:species]
  }
)

EventHandlers.add(:on_wild_pokemon_created, :footprints,
  proc { |pkmn|
    next unless Footprints.pending && pkmn.species == Footprints.pending
    Footprints.pending = nil
    t = Footprints.trail or next
    pkmn.footprint_find = true
    Footprints.dress(pkmn, t)
  }
)

#------------------------------------------------------------------------------
# Map hooks
#------------------------------------------------------------------------------
class Game_Map
  alias footprints_updateTileset updateTileset unless method_defined?(:footprints_updateTileset)
  def updateTileset
    footprints_updateTileset
    s = Footprints.spot
    Footprints.check(false) if s && s[:map_id] == @map_id && @map
  end
end

EventHandlers.add(:on_enter_map, :footprints, proc { |_old_map_id| Footprints.entered_map })

EventHandlers.add(:on_frame_update, :footprints,
  proc {
    Footprints.install
    Footprints.check if Graphics.frame_count % 10 == 0
  }
)

EventHandlers.add(:on_player_interact, :footprints,
  proc {
    next unless Footprints.here?
    Footprints.examine
  }
)

#==============================================================================
# The footprint's Pokédex page (like the Pokédex's info page, without the name)
#==============================================================================
class FootprintDexScene
  BASE   = Color.new(248, 248, 248)
  SHADOW = Color.new(0, 0, 0)

  def initialize(spot)
    @spot = spot
    @species = spot[:species]
    @page = 0
  end

  def dummy
    pkmn = Pokemon.new(@species, 5)
    case @spot[:kind]
    when :shadow  then pkmn.event_look = "SHADOW"
    when :event   then pkmn.event_look = @spot[:look]
    when :costume then pkmn.halloween = true
    end
    pkmn
  end

  def hidden_entry(data)
    text = data.pokedex_entry.to_s
    names = data.get_family_species.map { |s| GameData::Species.get(s).name } rescue [data.name]
    names.sort_by { |n| -n.length }.each { |n| text = text.gsub(/#{Regexp.escape(n)}/i, "?????") }
    text
  end

  def pages(overlay, text)
    out = []
    getLineBrokenChunks(overlay, text, Graphics.width - 8, nil, true).each do |chunk|
      n = (chunk[2] / 32) / 3
      out[n] = (out[n] || "") + chunk[0]
    end
    out.map { |p| p || "" }
  end

  def draw
    overlay = @sprites["overlay"].bitmap
    overlay.clear
    data = GameData::Species.get(@species)
    overlay.fill_rect(8, 272, 304, 14, Color.new(0, 0, 0))   # no PAGE / AREA / FORM
    textpos = [
      [_INTL("?????"), 134, 48, :left, BASE, SHADOW],
      [_INTL("HT"), 134, 112, :left, BASE, SHADOW],
      [_INTL("WT"), 134, 144, :left, BASE, SHADOW],
      [_INTL("???"), 56, 128, :left, BASE, SHADOW],
      [_INTL("{1} κΜ", data.category), 134, 80, :left, BASE, SHADOW]
    ]
    if System.user_language[3..4] == "US"
      inches = (data.height / 0.254).round
      pounds = (data.weight / 0.45359).round
      textpos.push([_ISPRINTF("{1:d}'{2:02d}\"", inches / 12, inches % 12), 310, 112, :right, BASE, SHADOW])
      textpos.push([_ISPRINTF("{1:4.1f} lbs.", pounds / 10.0), 310, 144, :right, BASE, SHADOW])
    else
      textpos.push([_ISPRINTF("{1:.1f} m", data.height / 10.0), 310, 112, :right, BASE, SHADOW])
      textpos.push([_ISPRINTF("{1:.1f} kg", data.weight / 10.0), 310, 144, :right, BASE, SHADOW])
    end
    @pages ||= pages(overlay, hidden_entry(data))
    @page = 0 if @page >= @pages.length
    overlay.blt(152, 255, @cursor.bitmap, Rect.new(0, 0, 16, 16)) if @page < @pages.length - 1
    drawTextEx(overlay, 6, 176, Graphics.width - 8, 3, @pages[@page] || "", BASE, SHADOW)
    if (file = GameData::Species.footprint_filename(@species))
      fp = RPG::Cache.load_bitmap("", file)
      overlay.blt(278, 16, fp, fp.rect)
      fp.dispose
    end
    data.types.each_with_index do |type, i|
      pos = GameData::Type.get(type).icon_position
      overlay.blt(134 + (70 * i), 24, @typebitmap.bitmap, Rect.new(0, pos * 14, 54, 14))
    end
    pbDrawTextPositions(overlay, textpos)
  end

  def main
    @viewport = Viewport.new(0, 0, Graphics.width, Graphics.height)
    @viewport.z = 99999
    @typebitmap = AnimatedBitmap.new(_INTL("Graphics/UI/types"))
    @cursor = AnimatedBitmap.new("Graphics/UI/Pokedex/white_cursor")
    @sprites = {}
    @sprites["background"] = IconSprite.new(0, 0, @viewport)
    @sprites["background"].setBitmap("Graphics/UI/Pokedex/bg_info")
    @sprites["mon"] = PokemonSprite.new(@viewport)
    @sprites["mon"].setOffset(PictureOrigin::CENTER)
    @sprites["mon"].x = 62
    @sprites["mon"].y = 72
    @sprites["mon"].setPokemonBitmap(dummy)
    @sprites["mon"].tone = Tone.new(0, 0, 0, 0)
    rgb = @spot[:kind] == :shadow ? Footprints::SHADOW_SILHOUETTE : Footprints::SILHOUETTE
    @sprites["mon"].color = Color.new(*rgb, 255)
    @sprites["overlay"] = BitmapSprite.new(Graphics.width, Graphics.height, @viewport)
    pbSetSystemFont(@sprites["overlay"].bitmap)
    draw
    pbFadeInAndShow(@sprites) { pbUpdateSpriteHash(@sprites) }
    loop do
      Graphics.update
      Input.update
      pbUpdateSpriteHash(@sprites)
      if Input.trigger?(Input::BACK)
        pbPlayCloseMenuSE
        break
      elsif Input.trigger?(Input::USE) || Input.trigger?(Input::DOWN)
        if @page < @pages.length - 1
          @page += 1
          pbPlayCursorSE
          draw
        elsif Input.trigger?(Input::USE)
          pbPlayCloseMenuSE
          break
        end
      elsif Input.trigger?(Input::UP) && @page > 0
        @page -= 1
        pbPlayCursorSE
        draw
      end
    end
    pbFadeOutAndHide(@sprites) { pbUpdateSpriteHash(@sprites) }
  ensure
    pbDisposeSpriteHash(@sprites) if @sprites
    @typebitmap&.dispose
    @cursor&.dispose
    @viewport&.dispose
  end
end

#------------------------------------------------------------------------------
# Debug: a footprint right here (on any grass / path tile under the player)
#------------------------------------------------------------------------------
MenuHandlers.add(:debug_menu, :footprint, {
  "name"        => _INTL("Make a footprint here"),
  "parent"      => :field_menu,
  "description" => _INTL("Put a random footprint on the grass / path tile under the player (Johto tileset, day, summer/fall/winter picture)."),
  "effect"      => proc {
    kinds = [_INTL("Random"), _INTL("Normal"), _INTL("Shadow"), _INTL("Today's event")]
    k = pbMessage(_INTL("Whose footprint?"), kinds, -1)
    next if k < 0
    owner = case k
            when 1 then [Footprints.pool.sample, nil, :normal]
            when 2 then (s = Footprints.shadow_pool.sample) ? [s, "SHADOW", :shadow] : nil
            when 3 then Footprints.event_pool.sample
            end
    if k > 0 && !owner
      pbMessage(_INTL("There's none of that kind today."))
    elsif Footprints.place($game_map, owner, [$game_player.x, $game_player.y])
      pbMessage(_INTL("A footprint is under the player."))
    else
      pbMessage(_INTL("Can't put one here (needs a grass or path tile, the Johto tileset in the day, and a picture with the footprint tiles)."))
    end
  }
})
