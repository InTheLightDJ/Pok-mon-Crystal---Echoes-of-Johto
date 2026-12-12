#===============================================================================
# Crafting - the Crafting Pouch
#   Crafting goods (items with the CraftingGood flag) never go in the Bag's
#   pockets, so they don't get in the way in battle menus. They go in a pouch
#   of their own; $bag.quantity / add / remove still work for them as normal,
#   so anything that gives or takes them needs no changes. You see the pouch in
#   the Crafting Box (PC).
#===============================================================================
class PokemonBag
  def crafting_pouch
    @crafting_pouch ||= {}
  end

  # goods that ended up in a pocket (older saves, debug) move into the pouch
  def move_goods_to_pouch
    @pockets.each do |pocket|
      next unless pocket
      pocket.reject! do |slot|
        next false unless slot && CraftingPouchBag.good_id(slot[0])
        crafting_pouch[slot[0]] = [crafting_pouch[slot[0]].to_i + slot[1], CraftingPouchBag::MAX].min
        true
      end
    end
  end
end

module CraftingPouchBag
  MAX = 999

  def self.good_id(item)
    data = GameData::Item.try_get(item)
    (data && data.has_flag?("CraftingGood")) ? data.id : nil
  end

  def quantity(item)
    id = CraftingPouchBag.good_id(item)
    id ? crafting_pouch[id].to_i : super
  end

  def can_add?(item, qty = 1)
    id = CraftingPouchBag.good_id(item)
    id ? crafting_pouch[id].to_i + qty <= MAX : super
  end

  def add(item, qty = 1)
    id = CraftingPouchBag.good_id(item)
    return super unless id
    return false if qty < 1 || crafting_pouch[id].to_i + qty > MAX
    crafting_pouch[id] = crafting_pouch[id].to_i + qty
    true
  end

  def remove(item, qty = 1)
    id = CraftingPouchBag.good_id(item)
    return super unless id
    have = crafting_pouch[id].to_i
    left = have - qty
    left > 0 ? crafting_pouch[id] = left : crafting_pouch.delete(id)
    have >= qty
  end
end

PokemonBag.prepend(CraftingPouchBag)

# "You put the Wax in your Crafting Pouch." instead of a Bag pocket
alias __crafting_pbReceiveItem pbReceiveItem unless defined?(__crafting_pbReceiveItem)
def pbReceiveItem(item, quantity = 1)
  data = GameData::Item.try_get(item)
  return __crafting_pbReceiveItem(item, quantity) unless data && data.has_flag?("CraftingGood")
  return false if quantity < 1 || !$bag.can_add?(data.id, quantity)
  name = (quantity > 1) ? data.portion_name_plural : data.portion_name
  pbMessage("\\me[Item get]" + _INTL("You obtained {1} \\c[1]{2}\\c[0]!", quantity, name) + "\\wtnp[40]")
  $bag.add(data.id, quantity)
  pbMessage(_INTL("You put the {1} in your Crafting Pouch.", name))
  true
end
