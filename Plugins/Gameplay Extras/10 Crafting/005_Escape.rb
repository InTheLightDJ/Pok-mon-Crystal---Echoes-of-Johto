#===============================================================================
# Crafting - built Pokémon break out (002_Recipes.rb mon(...))
#
# A Pokémon made in the Crafting Box doesn't come quietly: once you step away
# from the PC it smashes out (the screen shakes, it bursts out next to you,
# cries and bolts) and runs off to a place you've been that has wild Pokémon.
# It's on the loose there, at the level its recipe says, until you catch it:
# every wild encounter on that map has a LOOSE_CHANCE% chance to be it.
# Beat it or run and it's still out there. The Crafting Box reminds you.
#===============================================================================
module Crafting
  LOOSE_CHANCE   = 40
  NO_LOOSE_MAPS  = [510, 90]   # Ghost Town, Ghost Prison
  WALK_ENC_TYPES = %i[Land LandDay LandNight LandMorning LandAfternoon LandEvening Cave]

  class << self
    # the loose entry this wild battle is (forgotten if that encounter never
    # happened: a Repel... a double battle picks both in the same frame)
    def loose_pending
      @loose_pending = nil if @loose_pending && @pending_frame != Graphics.frame_count && !$game_temp.in_battle
      @loose_pending
    end

    attr_accessor :loose_fighting   # the loose one in the battle going on now

    def loose_pending=(e)
      @loose_pending = e
      @pending_frame = Graphics.frame_count
    end
  end

  module_function

  def loose
    $PokemonGlobal.crafted_loose
  end

  # somewhere you've been that has grass or cave encounters
  def escape_map
    version = $PokemonGlobal.encounter_version || 0
    walkable = []
    GameData::Encounter.each_of_version(version) do |enc|
      next if NO_LOOSE_MAPS.include?(enc.map)
      next unless enc.types.keys.any? { |t| WALK_ENC_TYPES.include?(t) }
      walkable << enc.map
    end
    walkable.uniq!
    seen = walkable.select { |m| $PokemonGlobal.visitedMaps[m] }
    return seen.sample if !seen.empty?
    return $game_map.map_id if walkable.include?($game_map.map_id)
    walkable.sample || $game_map.map_id
  end

  # made in the box: it'll break out once you leave the PC
  def escape(i)
    sp, lv, form = mon_parts(i)
    entry = { species: sp, level: lv, form: form, map: escape_map, shown: false }
    loose << entry
  end

  def loose_name(e)
    GameData::Species.get_species_form(e[:species], e[:form]).name rescue GameData::Species.get(e[:species]).name
  end

  # "Still on the loose: ..." (when the Crafting Box opens)
  def remind_loose
    list = loose.select { |e| e[:shown] }
    return if list.empty?
    names = list.first(4).map { |e| _INTL("{1} near {2}", loose_name(e), pbGetMapNameFromId(e[:map])) }
    pbMessage(_INTL("Still on the loose: {1}.", names.join(", ")))
  end

  # the break-out, on the map
  def play_escape(e)
    e[:shown] = true
    name = loose_name(e)
    pbSEPlay("Anim/Earth4")
    $game_screen.start_shake(5, 8, 16)
    pbWait(0.6)
    pbSEPlay("Anim/Crash")
    $game_screen.start_shake(9, 9, 10)
    viewport = Viewport.new(0, 0, Graphics.width, Graphics.height)
    viewport.z = 99_999
    sprite = PokemonSprite.new(viewport)
    sprite.setSpeciesBitmap(e[:species], 0, false, false, e[:form])
    sprite.setOffset(PictureOrigin::BOTTOM)
    x0 = $game_player.screen_x + 24
    y0 = $game_player.screen_y
    sprite.x = x0
    sprite.y = y0
    sprite.zoom_x = sprite.zoom_y = 0.1
    pbWait(0.25) { |t| sprite.zoom_x = sprite.zoom_y = 0.1 + (0.9 * t / 0.25) }
    sprite.zoom_x = sprite.zoom_y = 1.0
    Pokemon.play_cry(e[:species], e[:form])
    pbWait(0.6)
    pbSEPlay("Battle flee")
    dir = x0 < Graphics.width / 2 ? -1 : 1
    pbWait(0.5) { |t| sprite.x = x0 + dir * (Graphics.width * t / 0.5); sprite.opacity = 255 - (200 * t / 0.5) }
    sprite.dispose
    viewport.dispose
    pbMessage(_INTL("{1} burst out of the PC and ran off!", name))
    pbMessage(_INTL("It looked like it was headed for {1}. Better track it down!", pbGetMapNameFromId(e[:map])))
  end

  def play_pending_escapes
    loose.reject { |e| e[:shown] }.each { |e| play_escape(e) }
  end
end

class PokemonGlobalMetadata
  attr_writer :crafted_loose
  def crafted_loose
    @crafted_loose ||= []
  end
end

# the box reminds you what's still out there
module Crafting
  class << self
    alias escape_box box
    def box
      remind_loose
      escape_box
    end
  end
end

# the break-out plays once you're back on the map (the PC closed)
EventHandlers.add(:on_frame_update, :crafted_escape,
  proc {
    next unless $PokemonGlobal && !$PokemonGlobal.crafted_loose.empty?
    next if $PokemonGlobal.crafted_loose.all? { |e| e[:shown] }
    next if pbMapInterpreterRunning? || $game_temp.in_menu || $game_temp.message_window_showing
    next if $game_player.moving? || !$scene.is_a?(Scene_Map)
    Crafting.play_pending_escapes
  }
)

# it's in the grass where it ran
EventHandlers.add(:on_wild_species_chosen, :crafted_loose,
  proc { |encounter|
    next unless encounter.is_a?(Array) && $game_map && $PokemonGlobal
    next if Crafting.loose_pending   # one per battle
    next if $PokemonGlobal.roamEncounter || pbInBugContest? || pbInSafari?
    here = $PokemonGlobal.crafted_loose.select { |e| e[:shown] && e[:map] == $game_map.map_id }
    next if here.empty? || rand(100) >= Crafting::LOOSE_CHANCE
    e = here.sample
    encounter[0] = e[:species]
    encounter[1] = e[:level]
    Crafting.loose_pending = e
  }
)

EventHandlers.add(:on_wild_pokemon_created, :crafted_loose,
  proc { |pkmn|
    e = Crafting.loose_pending
    next unless e && pkmn.species == e[:species]
    Crafting.loose_fighting = e
    Crafting.loose_pending = nil
    if e[:form] > 0
      pkmn.form = e[:form]
      pkmn.reset_moves
    end
    pkmn.calc_stats
  }
)

EventHandlers.add(:on_wild_battle_end, :crafted_loose,
  proc { |species, _level, outcome|
    e = Crafting.loose_fighting
    Crafting.loose_fighting = nil
    next unless e && species == e[:species]
    if outcome == 4   # caught
      $PokemonGlobal.crafted_loose.delete(e)
    else
      pbMessage(_INTL("The {1} you built got away... It's still around here somewhere.", Crafting.loose_name(e)))
    end
  }
)
