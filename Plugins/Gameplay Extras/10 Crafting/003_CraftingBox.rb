#===============================================================================
# Crafting - the Crafting Box (PC menu) and Break Down (PC boxes)
#
#   PC > Crafting Box: put 2 to 4 things in (any item but Key Items, TMs/HMs
#   and Mail), craft, see what comes out. Recipes found go in the Recipe Book.
#   Nothing matched? Crafting.fallback: Plastics + Rock Chunk/Metal Hunk makes
#   Trash, Plastics + anything else makes a Potion, Berries make Berry Juice,
#   anything else is a lucky dip (mostly Trash).
#
#   PC box > a Pokémon > Break Down: it's gone, its crafting goods go to the
#   Crafting Pouch (000_Pouch.rb, 001_Drops.rb). Same rules as Release (no Eggs, no last Pokémon...).
#===============================================================================
class PokemonGlobalMetadata
  attr_writer :crafting_known
  def crafting_known
    @crafting_known ||= {}
  end
end

module Crafting
  MAX_SLOTS = 4
  LUCKY_DIP = [[:TRASH, 45], [:GOOD, 25], [:BERRY, 8], [:SUPERTRASH, 6], [:STARDUST, 3],
               [:NUGGET, 3], [:PEARL, 3], [:HONEY, 3], [:BIGMUSHROOM, 2], [:RARECANDY, 1],
               [:STARPIECE, 1]]

  module_function

  #-----------------------------------------------------------------------------
  # Recipe lookup
  #-----------------------------------------------------------------------------
  def item?(i)
    GameData::Item.exists?(i)
  end

  # a Pokémon output (002_Recipes.rb mon): :"@SPECIES:LEVEL:FORM"
  def mon?(i)
    i.is_a?(Symbol) && i.to_s.start_with?("@")
  end

  # -> [species, level, form]
  def mon_parts(i)
    sp, lv, form = i.to_s[1..].split(":")
    [sp.to_sym, lv.to_i, form.to_i]
  end

  def mon_ok?(i)
    sp, _lv, form = mon_parts(i)
    GameData::Species.exists?(sp) && (form == 0 || !GameData::Species.get_species_form(sp, form).nil?)
  rescue StandardError
    false
  end

  def output_ok?(out)
    return true if out == :MINT
    return (mon?(out) ? mon_ok?(out) : item?(out)) if out.is_a?(Symbol)
    out.all? { |i, _w, _q| i == :TCGPACK || i == :MINT || (mon?(i) ? mon_ok?(i) : item?(i)) }
  end

  # the recipes this game can make: [ingredients, output, key]
  def recipes
    @recipes ||= RECIPES.filter_map do |ings, out|
      next unless ings.all? { |i| i.is_a?(String) || item?(i) } && output_ok?(out)
      [ings, out, recipe_key(ings)]
    end
  end

  def recipe_key(ings)
    ings.map(&:to_s).sort.join("+")
  end

  def in_group?(item, group)
    data = GameData::Item.get(item)
    case group
    when "ANY"    then true
    when "BERRY"  then data.is_berry?
    when "BALL"   then data.is_poke_ball? && !NO_CRAFT_BALLS.include?(item)
    when "STATUS" then STATUS_HEALS.include?(item)
    when "FOSSIL" then FOSSILS.include?(item)
    else false
    end
  end

  # does this recipe take exactly these items? (groups match any member)
  def fits?(ings, items)
    return false if ings.length != items.length
    left = items.dup
    ings.select { |i| i.is_a?(Symbol) }.each do |i|
      idx = left.index(i)
      return false unless idx
      left.delete_at(idx)
    end
    groups = ings.select { |i| i.is_a?(String) }
    left.permutation.any? { |perm| perm.each_with_index.all? { |it, n| in_group?(it, groups[n]) } }
  end

  # the best recipe for these items: the one naming the most exact items
  def find(items)
    best = nil
    recipes.each do |rec|
      next unless fits?(rec[0], items)
      # exact items count most; a group ("BALL") beats "ANY"
      exact = rec[0].sum { |i| i.is_a?(Symbol) ? 10 : (i == "ANY" ? 0 : 1) }
      best = [rec, exact] if !best || exact > best[1]
    end
    best && best[0]
  end

  #-----------------------------------------------------------------------------
  # What comes out
  #-----------------------------------------------------------------------------
  # one roll of an output -> [item, qty]
  def roll(out)
    return [out, 1] if out.is_a?(Symbol) && out != :MINT
    return [mints.sample || :RARECANDY, 1] if out == :MINT
    total = out.sum { |_i, w, _q| w }
    n = rand(total)
    got = out[0]
    out.each do |o|
      if n < o[1]
        got = o
        break
      end
      n -= o[1]
    end
    i = (got[0] == :MINT) ? (mints.sample || :RARECANDY) : got[0]
    [i, got[2]]
  end

  def mints
    @mints ||= GameData::Item.keys.select { |k| k.to_s.end_with?("MINT") && GameData::Item.get(k).pocket == 2 }
  end

  # no recipe: the rules everyone can count on, then the lucky dip
  def fallback(items)
    if items.include?(:PLASTICS)
      return [:TRASH, 1] if items.include?(:ROCKCHUNK) || items.include?(:METALHUNK)
      return [:POTION, 1]
    end
    return [:BERRYJUICE, 1] if items.all? { |i| GameData::Item.get(i).is_berry? }
    # a near miss: a smaller mix inside this one is a recipe; it usually comes out
    sub = near_miss(items)
    return roll(sub[1]) if sub && rand(100) < 60
    total = LUCKY_DIP.sum { |_i, w| w }
    n = rand(total)
    LUCKY_DIP.each do |i, w|
      if n < w
        return [COMMON_GOODS.sample, 1] if i == :GOOD
        return [COMMON_BERRIES.sample, 1] if i == :BERRY
        return item?(i) ? [i, 1] : [:TRASH, 1]
      end
      n -= w
    end
    [:TRASH, 1]
  end

  # the biggest recipe hiding inside these items (not "anything" recipes)
  # (sorted first, so the slot order never changes which one is found)
  def near_miss(items)
    items = items.sort_by(&:to_s)
    (items.length - 1).downto(2) do |k|
      items.combination(k).each do |c|
        rec = find(c)
        return rec if rec && !rec[0].include?("ANY")
      end
    end
    nil
  end

  # for the Recipe Book: "Poké Ball", "Potion x2", "a random Mint"...
  def output_text(out)
    return _INTL("a random Mint") if out == :MINT
    return item_name(out) if out.is_a?(Symbol)
    if out.length == 1
      i, _w, qty = out[0]
      return qty > 1 ? _INTL("{1} x{2}", item_name(i), qty) : item_name(i)
    end
    names = out.map { |i, _w, _q| item_name(i) }.uniq
    return names[0] if names.length == 1
    names.length <= 3 ? names.join(_INTL(" or ")) : _INTL("{1}, {2} or something else", names[0], names[1])
  end

  def item_name(i)
    return mon_name(i) if mon?(i)
    return _INTL("a TCG Booster Pack") if i == :TCGPACK
    return _INTL("a random Mint") if i == :MINT
    data = GameData::Item.get(i)
    # "TM26 Earthquake", so the Recipe Book says which move it is
    if data.respond_to?(:is_machine?) && data.is_machine? && data.move
      move = GameData::Move.try_get(data.move)
      return _INTL("{1} {2}", data.name, move.name) if move
    end
    data.name
  end

  # "Burmy (Sandy Cloak) Lv. 10"
  def mon_name(i)
    sp, lv, form = mon_parts(i)
    data = GameData::Species.get_species_form(sp, form) rescue nil
    data ||= GameData::Species.get(sp)
    name = data.name
    fname = data.respond_to?(:form_name) ? data.form_name.to_s : ""
    name = _INTL("{1} ({2})", name, fname) if form > 0 && !fname.empty?
    _INTL("{1} Lv. {2}", name, lv)
  end

  # free places for new Pokémon (party + boxes)
  def mon_room
    room = Settings::MAX_PARTY_SIZE - $player.party.length
    $PokemonStorage.maxBoxes.times { |b| room += $PokemonStorage.maxPokemon(b) - $PokemonStorage[b].nitems }
    room
  end

  def give_mon(i)
    sp, lv, form = mon_parts(i)
    pkmn = Pokemon.new(sp, lv)
    pkmn.form = form if form > 0
    pkmn.reset_moves if form > 0
    pkmn.calc_stats
    pbAddPokemon(pkmn)
  end

  def ing_text(ings)
    ings.map do |i|
      case i
      when "BERRY"  then _INTL("any Berry")
      when "BALL"   then _INTL("any Poké Ball")
      when "STATUS" then _INTL("any status heal")
      when "FOSSIL" then _INTL("any fossil")
      when "ANY"    then _INTL("anything")
      else item_name(i)
      end
    end.join(" + ")
  end

  #-----------------------------------------------------------------------------
  # The Crafting Box
  #-----------------------------------------------------------------------------
  def can_use?(item)
    data = GameData::Item.get(item)
    return false if data.is_key_item? || data.is_important? || data.is_machine? || data.is_mail?
    true
  end

  # the Crafting Box screen (004_Screen.rb)
  def box
    # the fade's black goes under the screen (99_990), or it hides it
    pbFadeOutIn(99_980) { Screen.new.main }
  end

  def craft(slots)
    items = slots.compact
    if items.length < 2
      pbMessage(_INTL("Put at least 2 things in the Crafting Box."))
      return
    end
    need = items.tally
    if need.any? { |it, n| $bag.quantity(it) < n }
      pbMessage(_INTL("You don't have enough of those anymore."))
      slots.clear
      return
    end
    times = need.map { |it, n| $bag.quantity(it) / n }.min
    if times > 1
      params = ChooseNumberParams.new
      params.setRange(1, times)
      params.setDefaultValue(1)
      params.setCancelValue(0)
      times = pbMessageChooseNumber(_INTL("Craft how many times? (You have enough for {1}.)", times), params)
      return if times <= 0
    end
    rec = find(items)
    got = Hash.new(0)
    packs = 0
    times.times do
      item, qty = rec ? roll(rec[1]) : fallback(items)
      item == :TCGPACK ? packs += qty : got[item] += qty
    end
    mons = got.select { |it, _q| mon?(it) }
    got.reject! { |it, _q| mon?(it) }
    unless got.all? { |it, qty| $bag.can_add?(it, qty) }
      pbMessage(_INTL("Your Bag is too full for what would come out."))
      return
    end
    need.each { |it, n| $bag.remove(it, n * times) }
    pbSEPlay("PC access")
    pbMessage(_INTL("Clink... clank... whirr..."))
    got.each { |it, qty| pbReceiveItem(it, qty) }
    # something alive: it breaks out of the PC once you leave it (005_Escape.rb)
    unless mons.empty?
      pbSEPlay("Anim/Earth4")
      pbMessage(_INTL("...It's moving! The Crafting Box is rattling like crazy!"))
      mons.each { |it, qty| qty.times { Crafting.escape(it) } }
    end
    if packs > 0
      yield false if block_given?   # the box screen steps aside for the pack opening
      packs.times { |n| give_tcg_pack(n > 0) }
      yield true if block_given?
    end
    if rec
      known = $PokemonGlobal.crafting_known
      unless known[rec[2]]
        known[rec[2]] = true
        pbMessage(_INTL("\\me[Item get]New recipe! It's in your Recipe Book now."))
      end
    elsif got.keys == [:TRASH] && mons.empty?
      pbMessage(_INTL("Hmm... that didn't come out quite right."))
    end
    slots.clear if need.any? { |it, n| $bag.quantity(it) < n }
  end

  def give_tcg_pack(another)
    if defined?(pbTCGOpenBooster)
      pbTCGOpenBooster(:RANDOM_BOOSTER, another)
    else
      pbReceiveItem(:BOOSTERPACK)
    end
  rescue StandardError => e
    echoln("[Crafting] TCG pack failed: #{e.message}")
    pbReceiveItem(:BOOSTERPACK)
  end

  def recipe_book
    known = $PokemonGlobal.crafting_known
    list = recipes.select { |rec| known[rec[2]] }.uniq { |rec| rec[2] }
    total = recipes.map { |rec| rec[2] }.uniq.length
    if list.empty?
      pbMessage(_INTL("Your Recipe Book is empty. Try putting things in the Crafting Box and see what comes out!"))
      return
    end
    lines = list.map { |ings, out, _k| _INTL("{1} = {2}", ing_text(ings), output_text(out)) }
    pbMessage(_INTL("Recipes found: {1} of {2}.", list.length, total))
    idx = 0
    loop do
      idx = pbMessage(_INTL("Recipe Book ({1}/{2})", list.length, total), lines + [_INTL("Close")], -1, nil, idx)
      break if idx < 0 || idx >= lines.length
      pbMessage(lines[idx])
    end
  end
end

MenuHandlers.add(:pc_menu, :crafting_box, {
  "name"      => _INTL("Crafting Box"),
  "order"     => 22,
  "effect"    => proc { |menu|
    pbSEPlay("PC access")
    Crafting.box
    next false
  }
})

#===============================================================================
# Break Down (PC boxes)
#===============================================================================
class PokemonStorageScreen
  def pbBreakDown(selected, heldpoke)
    box = selected[0]
    index = selected[1]
    pokemon = (heldpoke) ? heldpoke : @storage[box, index]
    return if !pokemon
    if pokemon.egg?
      pbDisplay(_INTL("You can't break down an Egg."))
      return
    elsif pokemon.mail
      pbDisplay(_INTL("Please remove the mail."))
      return
    elsif pokemon.cannot_release
      pbDisplay(_INTL("{1} refuses to leave you!", pokemon.name))
      return
    end
    if box == -1 && pbAbleCount <= 1 && pbAble?(pokemon) && !heldpoke
      pbPlayBuzzerSE
      pbDisplay(_INTL("That's your last Pokémon!"))
      return
    end
    command = pbShowCommands(_INTL("Break down {1} for good? It can give: {2}.", pokemon.name,
                                   Crafting.drop_text(pokemon.species_data)),
                             [_INTL("No"), _INTL("Yes")])
    return if command != 1
    got = Crafting.roll_drops(pokemon)
    $bag.add(pokemon.item_id) if pokemon.hasItem?
    pkmnname = pokemon.name
    @scene.pbRelease(selected, heldpoke)
    if heldpoke
      @heldpkmn = nil
    else
      @storage.pbDelete(box, index)
    end
    @scene.pbRefresh
    pbSEPlay("PC access")
    parts = got.map do |item, qty|
      $bag.add(item, qty)
      name = (qty > 1) ? GameData::Item.get(item).name_plural : GameData::Item.get(item).name
      "#{qty} #{name}"
    end
    pbDisplay(_INTL("{1} was broken down! You got {2}.", pkmnname, parts.join(_INTL(" and "))))
    pbReturnRoamerAfterRelease(pokemon, pkmnname) if respond_to?(:pbReturnRoamerAfterRelease)
    @scene.pbRefresh
  end
end
