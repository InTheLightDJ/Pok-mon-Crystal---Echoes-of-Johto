#===============================================================================
# Crafting - what a Pokémon breaks down into (PC box > Break Down)
#
#   Crafting.drops(species_data) -> [[item, chance%], ...]   (1 to 3 entries)
#
# Every species gets drops: its own entry in SPECIES_DROPS if it has one (keyed
# by the base species, so every form shares it), otherwise they're worked out
# from its category ("Fish Pokémon", "Flower Pokémon"...), its types and its
# Egg Groups. Legendaries, Mythicals, Ultra Beasts, Paradox and big pseudo-
# legends get a shot at the rare goods. Blood bosses always drop Scabs.
#
# When it breaks down: a 100% drop gives 1 (+1 at Lv.34, +1 at Lv.68), the
# others roll their chance and give 1. A shiny gives double, plus Shiny Dust.
#===============================================================================
module Crafting
  # the crafting goods (PBS/items.txt, Flags = CraftingGood)
  GOODS = %i[METALHUNK FISHSLIME PURPLEGOO PLASTICS LEAF POLLEN GUNPOWDER FRUIT
             SCALES WAX GHOSTWRAP TRASH PAPER ROCKCHUNK SAND FEATHER FURTUFT
             ICECRYSTAL SPARKCOIL BONEBIT SILKTHREAD MUSHROOMCAP SWEETSAP
             DARKSHARD MINDGEL MUSCLEFIBER DRAGONEMBER PIXIEDUST ANCIENTSHARD
             SHINYDUST LUCKYCLOVER STARCORE MYSTICESSENCE SCABS]
  # goods no Pokémon drops: they can only be crafted (002_Recipes.rb)
  CRAFTED_GOODS = %i[SUPERTRASH ALLOYINGOT AMBERRESIN PRISMSHARD SYNTHSEED SYNTHSHELL
                     MINTSPRIG CHAOSGEL VITALNECTAR VOIDCORE FUSIONCORE BLANKDISC]
  COMMON_GOODS = %i[METALHUNK FISHSLIME PURPLEGOO PLASTICS LEAF POLLEN GUNPOWDER
                    FRUIT SCALES WAX TRASH PAPER ROCKCHUNK SAND FEATHER FURTUFT
                    ICECRYSTAL SPARKCOIL BONEBIT SILKTHREAD MUSHROOMCAP]
  # the most a rare good can drop at, whatever slot it lands in
  RARE_CAP = { GHOSTWRAP: 40, DRAGONEMBER: 30, ANCIENTSHARD: 25, SHINYDUST: 10,
               LUCKYCLOVER: 30, STARCORE: 15, MYSTICESSENCE: 40 }

  TYPE_GOODS = {
    NORMAL: %i[FURTUFT PAPER],         FIRE: %i[GUNPOWDER WAX],
    WATER: %i[FISHSLIME SCALES],       ELECTRIC: %i[SPARKCOIL PLASTICS],
    GRASS: %i[LEAF FRUIT POLLEN],      ICE: %i[ICECRYSTAL FISHSLIME],
    FIGHTING: %i[MUSCLEFIBER BONEBIT], POISON: %i[PURPLEGOO TRASH],
    GROUND: %i[SAND ROCKCHUNK],        FLYING: %i[FEATHER],
    PSYCHIC: %i[MINDGEL PAPER],        BUG: %i[POLLEN SILKTHREAD],
    ROCK: %i[ROCKCHUNK SAND],          GHOST: %i[GHOSTWRAP WAX],
    DRAGON: %i[SCALES DRAGONEMBER],    DARK: %i[DARKSHARD FURTUFT],
    STEEL: %i[METALHUNK SPARKCOIL],    FAIRY: %i[PIXIEDUST SWEETSAP]
  }
  EGG_GOODS = {
    Monster: :BONEBIT, Water1: :FISHSLIME, Water2: :SCALES, Water3: :ROCKCHUNK,
    Bug: :SILKTHREAD, Flying: :FEATHER, Field: :FURTUFT, Fairy: :PIXIEDUST,
    Grass: :LEAF, HumanLike: :MUSCLEFIBER, Mineral: :ROCKCHUNK,
    Amorphous: :PURPLEGOO, Dragon: :SCALES, Ditto: :PLASTICS
  }
  # [pattern on the species' category, goods]
  CATEGORY_GOODS = [
    [/fish|carp|angler|eel|whisker/i,           %i[FISHSLIME SCALES PLASTICS]],
    [/flower|bloom|pollen|seed|blossom|bouquet|garden/i, %i[POLLEN LEAF]],
    [/fruit|apple|coconut|cherry|melon|pear/i,   %i[FRUIT SWEETSAP]],
    [/candle|lamp|chandelier/i,                  %i[WAX GHOSTWRAP]],
    [/sludge|trash|garbage|pollut|toxic/i,       %i[PURPLEGOO TRASH]],
    [/mushroom|fungus/i,                         %i[MUSHROOMCAP POLLEN]],
    [/bee|honey/i,                               %i[WAX SWEETSAP]],
    [/bone|skull/i,                              %i[BONEBIT]],
    [/fossil|ancient|prehistoric/i,              %i[ANCIENTSHARD BONEBIT]],
    [/barrier|mime|virtual|balloon|ball|toy|doll/i, %i[PLASTICS]],
    [/worm|cocoon|string|silk|spider/i,          %i[SILKTHREAD]],
    [/puppet|mummy|spirit|grudge|disguise/i,     %i[GHOSTWRAP]],
    [/meteor|comet|cosmic/i,                     %i[STARCORE]],
    [/magnet|clock|gear|key|iron|metal/i,        %i[METALHUNK]],
    [/volcano|lava|bomb|coal|explo/i,            %i[GUNPOWDER]],
    [/bird|wing|feather/i,                       %i[FEATHER]],
    [/gem|jewel|crystal/i,                       %i[SHINYDUST]],
    [/egg|happiness|lucky|hearing/i,             %i[LUCKYCLOVER]],
    [/dragon/i,                                  %i[DRAGONEMBER]]
  ]

  # hand-picked drops: base species => [[good, chance], ...] (all its forms too)
  SPECIES_DROPS = {}
  {
    %i[GRIMER MUK]                    => [[:PURPLEGOO, 100], [:TRASH, 60], [:GUNPOWDER, 10]],
    %i[TRUBBISH GARBODOR]             => [[:TRASH, 100], [:PLASTICS, 50], [:PURPLEGOO, 30]],
    %i[KOFFING WEEZING]               => [[:GUNPOWDER, 100], [:PURPLEGOO, 50], [:TRASH, 20]],
    %i[GULPIN SWALOT]                 => [[:PURPLEGOO, 100], [:TRASH, 50], [:FRUIT, 20]],
    %i[STUNKY SKUNTANK]               => [[:PURPLEGOO, 100], [:FURTUFT, 50], [:GUNPOWDER, 20]],
    %i[MAGIKARP]                      => [[:FISHSLIME, 100], [:SCALES, 50]],
    %i[GYARADOS]                      => [[:SCALES, 100], [:FISHSLIME, 50], [:DRAGONEMBER, 15]],
    %i[FEEBAS]                        => [[:FISHSLIME, 100], [:SCALES, 40], [:SHINYDUST, 3]],
    %i[MILOTIC]                       => [[:SCALES, 100], [:SWEETSAP, 40], [:SHINYDUST, 6]],
    %i[QWILFISH OVERQWIL]             => [[:FISHSLIME, 100], [:PLASTICS, 50], [:PURPLEGOO, 40]],
    %i[WAILMER WAILORD]               => [[:PLASTICS, 100], [:FISHSLIME, 50]],
    %i[REMORAID OCTILLERY]            => [[:FISHSLIME, 100], [:PLASTICS, 40], [:GUNPOWDER, 20]],
    %i[BULBASAUR IVYSAUR]             => [[:POLLEN, 100], [:LEAF, 60]],
    %i[VENUSAUR]                      => [[:POLLEN, 100], [:LEAF, 60], [:FRUIT, 25]],
    %i[MIMEJR MRMIME MRRIME]          => [[:PLASTICS, 100], [:MINDGEL, 40], [:PAPER, 20]],
    %i[PORYGON PORYGON2 PORYGONZ]     => [[:PLASTICS, 100], [:SPARKCOIL, 40], [:PAPER, 25]],
    %i[VOLTORB ELECTRODE]             => [[:GUNPOWDER, 100], [:PLASTICS, 60], [:SPARKCOIL, 30]],
    %i[MAGNEMITE MAGNETON MAGNEZONE]  => [[:METALHUNK, 100], [:SPARKCOIL, 60], [:PLASTICS, 15]],
    %i[KLINK KLANG KLINKLANG]         => [[:METALHUNK, 100], [:SPARKCOIL, 40]],
    %i[ROTOM]                         => [[:SPARKCOIL, 100], [:PLASTICS, 50], [:GHOSTWRAP, 30]],
    %i[DITTO]                         => [[:PLASTICS, 100], [:PURPLEGOO, 40], [:MINDGEL, 10]],
    %i[LITWICK LAMPENT CHANDELURE]    => [[:WAX, 100], [:GHOSTWRAP, 40], [:GUNPOWDER, 20]],
    %i[COMBEE VESPIQUEN]              => [[:WAX, 100], [:SWEETSAP, 50], [:HONEY, 20]],
    %i[CUTIEFLY RIBOMBEE]             => [[:POLLEN, 100], [:PIXIEDUST, 50], [:HONEY, 15]],
    %i[TROPIUS]                       => [[:FRUIT, 100], [:LEAF, 60], [:FEATHER, 30]],
    %i[EXEGGCUTE EXEGGUTOR]           => [[:FRUIT, 100], [:LEAF, 40], [:MINDGEL, 20]],
    %i[APPLIN FLAPPLE APPLETUN DIPPLIN HYDRAPPLE] => [[:FRUIT, 100], [:SWEETSAP, 40], [:DRAGONEMBER, 20]],
    %i[CHERUBI CHERRIM]               => [[:FRUIT, 100], [:POLLEN, 50]],
    %i[BOUNSWEET STEENEE TSAREENA]    => [[:FRUIT, 100], [:SWEETSAP, 40]],
    %i[SHUCKLE]                       => [[:FRUIT, 100], [:ROCKCHUNK, 40], [:BERRYJUICE, 30]],
    %i[MUNCHLAX SNORLAX]              => [[:FURTUFT, 100], [:FRUIT, 50], [:LEFTOVERS, 5]],
    %i[MILTANK]                       => [[:FURTUFT, 100], [:MOOMOOMILK, 50], [:SWEETSAP, 20]],
    %i[HAPPINY CHANSEY BLISSEY]       => [[:FURTUFT, 100], [:SWEETSAP, 40], [:LUCKYCLOVER, 25]],
    %i[AUDINO]                        => [[:FURTUFT, 100], [:SWEETSAP, 30], [:LUCKYCLOVER, 20]],
    %i[FARFETCHD SIRFETCHD]           => [[:FEATHER, 100], [:LEAF, 40], [:LEEK, 15]],
    %i[CUBONE MAROWAK]                => [[:BONEBIT, 100], [:SAND, 40], [:RAREBONE, 3]],
    %i[MANDIBUZZ VULLABY]             => [[:FEATHER, 100], [:BONEBIT, 50], [:DARKSHARD, 20]],
    %i[UNOWN]                         => [[:PAPER, 100], [:MINDGEL, 40], [:MYSTICESSENCE, 3]],
    %i[SMEARGLE]                      => [[:PAPER, 100], [:FURTUFT, 40], [:PIXIEDUST, 10]],
    %i[DELIBIRD]                      => [[:FEATHER, 100], [:PAPER, 50], [:ICECRYSTAL, 40]],
    %i[STARYU]                        => [[:FISHSLIME, 100], [:MINDGEL, 40], [:STARCORE, 4]],
    %i[STARMIE]                       => [[:MINDGEL, 100], [:FISHSLIME, 50], [:STARCORE, 8]],
    %i[CLEFFA CLEFAIRY CLEFABLE]      => [[:PIXIEDUST, 100], [:SWEETSAP, 40], [:STARCORE, 5]],
    %i[LUNATONE SOLROCK]              => [[:ROCKCHUNK, 100], [:MINDGEL, 40], [:STARCORE, 6]],
    %i[MINIOR]                        => [[:ROCKCHUNK, 100], [:STARCORE, 15], [:SHINYDUST, 10]],
    %i[SABLEYE]                       => [[:DARKSHARD, 100], [:GHOSTWRAP, 40], [:SHINYDUST, 6]],
    %i[CARBINK DIANCIE]               => [[:ROCKCHUNK, 100], [:PIXIEDUST, 50], [:SHINYDUST, 8]],
    %i[SHUPPET BANETTE]               => [[:GHOSTWRAP, 100], [:TRASH, 30], [:SILKTHREAD, 20]],
    %i[YAMASK COFAGRIGUS RUNERIGUS]   => [[:GHOSTWRAP, 100], [:METALHUNK, 30], [:SAND, 20]],
    %i[MIMIKYU]                       => [[:GHOSTWRAP, 100], [:PIXIEDUST, 30], [:PAPER, 20]],
    %i[DRIFLOON DRIFBLIM]             => [[:PLASTICS, 100], [:GHOSTWRAP, 50]],
    %i[SINISTEA POLTEAGEIST]          => [[:GHOSTWRAP, 100], [:SWEETSAP, 40], [:LEAF, 20]],
    %i[SPINARAK ARIADOS JOLTIK GALVANTULA] => [[:SILKTHREAD, 100], [:POLLEN, 30], [:SPARKCOIL, 20]],
    %i[CATERPIE METAPOD WEEDLE KAKUNA WURMPLE SILCOON CASCOON SEWADDLE SWADLOON SCATTERBUG SPEWPA] =>
                                         [[:SILKTHREAD, 100], [:POLLEN, 40], [:LEAF, 20]],
    %i[BUTTERFREE BEAUTIFLY VIVILLON LEAVANNY] => [[:POLLEN, 100], [:SILKTHREAD, 50], [:SHINYDUST, 2]],
    %i[PARAS PARASECT SHROOMISH BRELOOM FOONGUS AMOONGUSS MORELULL SHIINOTIC] =>
                                         [[:MUSHROOMCAP, 100], [:POLLEN, 40], [:LEAF, 20]],
    %i[TEDDIURSA URSARING]            => [[:FURTUFT, 100], [:SWEETSAP, 40], [:HONEY, 10]],
    %i[SLUGMA MAGCARGO]               => [[:GUNPOWDER, 100], [:ROCKCHUNK, 50], [:WAX, 25]],
    %i[TORKOAL]                       => [[:GUNPOWDER, 100], [:ROCKCHUNK, 40], [:SAND, 20]],
    %i[BONSLY SUDOWOODO]              => [[:ROCKCHUNK, 100], [:LEAF, 40], [:PAPER, 15]],
    %i[OMANYTE OMASTAR KABUTO KABUTOPS AERODACTYL LILEEP CRADILY ANORITH ARMALDO
       CRANIDOS RAMPARDOS SHIELDON BASTIODON TIRTOUGA CARRACOSTA ARCHEN ARCHEOPS
       TYRUNT TYRANTRUM AMAURA AURORUS] => [[:ROCKCHUNK, 100], [:BONEBIT, 50], [:ANCIENTSHARD, 25]],
    %i[KECLEON]                       => [[:SCALES, 100], [:PLASTICS, 40], [:PIXIEDUST, 20]],
    %i[ABRA KADABRA ALAKAZAM]         => [[:MINDGEL, 100], [:METALHUNK, 30], [:PAPER, 20]],
    %i[MEOWTH PERSIAN]                => [[:FURTUFT, 100], [:METALHUNK, 30], [:NUGGET, 3]],
    %i[GIMMIGHOUL GHOLDENGO]          => [[:METALHUNK, 100], [:GHOSTWRAP, 40], [:NUGGET, 10]],
    %i[SLOWPOKE]                      => [[:FISHSLIME, 100], [:MINDGEL, 40], [:SLOWPOKETAIL, 15]],
    %i[SPIRITOMB]                     => [[:GHOSTWRAP, 100], [:DARKSHARD, 50], [:ROCKCHUNK, 30]]
  }.each { |list, drops| list.each { |sp| SPECIES_DROPS[sp] = drops } }

  BLOOD_EXTRA = %i[BLACKTOSE]   # blood bosses without "BLOOD" in their id

  module_function

  def good?(item)
    GOODS.include?(item.to_sym)
  end

  def blood?(sp)
    s = sp.to_s
    s.start_with?("BLOOD") || BLOOD_EXTRA.include?(sp.to_sym)
  end

  def drops(sd)
    sd = GameData::Species.get(sd) unless sd.is_a?(GameData::Species)
    @drop_cache ||= {}
    @drop_cache[sd.id] ||= begin
      list = (SPECIES_DROPS[sd.species] || work_out(sd)).select do |item, ch|
        ch > 0 && GameData::Item.exists?(item)
      end
      list = [[:TRASH, 100]] if list.empty?
      list
    end
  end

  def work_out(sd)
    cands = []
    add = ->(g) { cands << g if g && !cands.include?(g) }
    types = sd.types.uniq
    cat = sd.real_category.to_s
    if blood?(sd.species)
      # blood bosses: Scabs, then the base Pokémon's goods, then a rare one
      out = [[:SCABS, 100]]
      g = (TYPE_GOODS[types[0]] || [:DARKSHARD])[0]
      out << [g, 60]
      out << [:MYSTICESSENCE, 30]
      return out
    end
    CATEGORY_GOODS.each { |re, goods| goods.each { |g| add.(g) } if cat =~ re }
    types.each { |t| add.((TYPE_GOODS[t] || [])[0]) }
    (sd.egg_groups || []).each { |e| add.(EGG_GOODS[e]) }
    types.each { |t| (TYPE_GOODS[t] || [])[1..].to_a.each { |g| add.(g) } }
    add.(:FURTUFT) if cands.empty?
    # a rare good never leads (the first drop is a sure thing)
    lead = cands.find { |g| !RARE_CAP[g] }
    cands = [lead] + (cands - [lead]) if lead
    # how many: by its total base stats, plus its id so it isn't all the same
    bst = sd.base_stats.values.sum
    n = 1 + (bst >= 300 ? 1 : 0) + ((bst >= 450 || sd.id.to_s.sum.odd?) ? 1 : 0)
    n = n.clamp(1, 3)
    chances = [100, 50, 25]
    out = []
    cands.first(n).each_with_index do |g, i|
      out << [g, [chances[i], RARE_CAP[g] || 100].min]
    end
    out[0][1] = 100   # the first is always a sure thing
    # special Pokémon: the last slot becomes a rare good
    flags = sd.flags || []
    rare = if flags.include?("Legendary") || flags.include?("Mythical")
             [:MYSTICESSENCE, 40]
           elsif flags.include?("UltraBeast") || flags.include?("Paradox")
             [:MYSTICESSENCE, 20]
           elsif bst >= 600
             [:MYSTICESSENCE, 8]
           end
    if rare
      out << rare if out.length < 3
      out[-1] = rare if out.length == 3 && out[-1][0] != rare[0]
      out[1] = [:STARCORE, 15] if out.length == 3 && rare[1] == 40
    end
    out
  end

  def rare?(item)
    RARE_CAP.key?(item)
  end

  # rolls what this Pokémon breaks down into -> { item => qty }
  # Always something, never more than 2 kinds of goods:
  #   - a rare drop comes on its own (blood bosses still keep their Scabs)
  #   - otherwise the sure drop, maybe plus one more
  #   - shiny: Shiny Dust takes the second spot
  def roll_drops(pkmn)
    list = drops(pkmn.species_data)
    blood = blood?(pkmn.species)
    sure = list.find { |_i, ch| ch >= 100 } || list[0]
    rare = list.find { |item, ch| rare?(item) && ch < 100 && rand(100) < ch }
    got = {}
    if blood
      got[:SCABS] = pkmn.shiny? ? 3 : 2
    elsif rare
      got[rare[0]] = 1
    else
      got[sure[0]] = (pkmn.level >= 50 || pkmn.shiny?) ? 2 : 1
    end
    if pkmn.shiny?
      got[:SHINYDUST] = 1 if got.length < 2
    elsif blood && rare
      got[rare[0]] = 1
    elsif !rare
      extra = list.find do |item, ch|
        !got.key?(item) && !rare?(item) && ch < 100 && rand(100) < ch
      end
      got[extra[0]] = 1 if extra && !got.key?(extra[0])
    end
    got
  end

  # "Purple Goo, Trash (sometimes), Gunpowder (rarely)"
  def drop_text(sd)
    drops(sd).map do |item, ch|
      name = GameData::Item.get(item).name
      if ch >= 100 then name
      elsif ch >= 50 then _INTL("{1} (often)", name)
      elsif ch >= 20 then _INTL("{1} (sometimes)", name)
      else _INTL("{1} (rarely)", name)
      end
    end.join(", ")
  end
end
