#===============================================================================
# Crafting - the recipes (PC > Crafting Box)
#
#   r ING, ING[, ING[, ING]], OUT
#     ING: an item id (:LEAF) or a group: "BERRY" any Berry, "BALL" any normal
#          Poké Ball, "STATUS" any status heal, "ANY" anything at all
#     OUT: an item id, q(item, qty), pick(a, b, ...) for an even random pick,
#          odds([item, weight, qty], ...) for a weighted one, or :TCGPACK
# Every recipe makes one set thing (random only on the junk paths: Trash or
# Super Trash going in, or an "ANY"). Order of ingredients never matters. The same set twice: the first one wins
# (tools test warns). Recipes using an item this game doesn't have are skipped.
# Nothing matched? See Crafting.fallback in 003_CraftingBox.rb.
#===============================================================================
module Crafting
  RECIPES = []
  GROUPS  = {}

  module_function

  def r(*args)
    out = args.pop
    RECIPES << [args, out]
  end
  def q(item, qty);  [[item, 1, qty]];                 end
  def pick(*items);  items.map { |i| [i, 1, 1] };      end
  def odds(*list);   list;                             end
  # a Pokémon comes out (at this level, in this form): :"@SPECIES:LEVEL:FORM"
  def mon(species, level, form = 0); :"@#{species}:#{level}:#{form}"; end

  # "FOSSIL": any fossil (not Old Amber: four fossils make one)
  FOSSILS = %i[HELIXFOSSIL DOMEFOSSIL ROOTFOSSIL CLAWFOSSIL SKULLFOSSIL ARMORFOSSIL
               COVERFOSSIL PLUMEFOSSIL JAWFOSSIL SAILFOSSIL
               FOSSILIZEDBIRD FOSSILIZEDFISH FOSSILIZEDDRAKE FOSSILIZEDDINO]

  STATUS_HEALS = %i[ANTIDOTE BURNHEAL ICEHEAL AWAKENING PARALYZEHEAL]
  # balls the box never takes in a group or hands out (special ones)
  NO_CRAFT_BALLS = %i[MASTERBALL GHOSTBALL SUPERGHOSTBALL BLOODBALL BEASTBALL RIFTBALL PLIPBALL
                      GSBALL PARKBALL CHERISHBALL STRANGEBALL ORIGINBALL]

  #-----------------------------------------------------------------------------
  # Poké Balls
  #-----------------------------------------------------------------------------
  r :METALHUNK, :METALHUNK,                          :POKEBALL
  r :METALHUNK, :PLASTICS,                           q(:POKEBALL, 2)
  r :METALHUNK, :METALHUNK, :PLASTICS,               :GREATBALL
  r :POKEBALL, :POKEBALL, :METALHUNK,                :GREATBALL
  r :GREATBALL, :GREATBALL, :SPARKCOIL,              :ULTRABALL
  r :METALHUNK, :METALHUNK, :SPARKCOIL, :PLASTICS,   :ULTRABALL
  r :METALHUNK, :STARCORE, :MYSTICESSENCE, :SHINYDUST, :MASTERBALL
  r :ULTRABALL, :STARCORE, :STARCORE, :MYSTICESSENCE,  :MASTERBALL
  r "BALL", "BALL", "BALL", :SHINYDUST,              q(:ULTRABALL, 2)
  r :POKEBALL, :FISHSLIME,                           :DIVEBALL
  r :POKEBALL, :FISHSLIME, :FISHSLIME,               :LUREBALL
  r :POKEBALL, :SILKTHREAD,                          :NETBALL
  r :POKEBALL, :DARKSHARD,                           :DUSKBALL
  r :POKEBALL, :LEAF,                                :NESTBALL
  r :POKEBALL, :SPARKCOIL, :FEATHER,                 :QUICKBALL
  r :POKEBALL, :SPARKCOIL, :METALHUNK,               :TIMERBALL
  r :POKEBALL, :PAPER, :PAPER,                       :REPEATBALL
  r :POKEBALL, :SWEETSAP,                            :HEALBALL
  r :POKEBALL, :POTION,                              :HEALBALL
  r :POKEBALL, :SILKTHREAD, :FURTUFT,                :LUXURYBALL
  r :POKEBALL, :PLASTICS, :PAPER,                    q(:PREMIERBALL, 2)
  r :POKEBALL, :MUSCLEFIBER,                         :LEVELBALL
  r :POKEBALL, :PIXIEDUST,                           :MOONBALL
  r :POKEBALL, :LEAF, :FRUIT,                        :FRIENDBALL
  r :POKEBALL, :SWEETSAP, :PIXIEDUST,                :LOVEBALL
  r :POKEBALL, :ROCKCHUNK, :METALHUNK,               :HEAVYBALL
  r :POKEBALL, :FEATHER,                             :FASTBALL
  r :POKEBALL, :POLLEN, :SILKTHREAD,                 :SPORTBALL
  r :POKEBALL, :MINDGEL,                             :DREAMBALL
  r :FEATHER, :FEATHER, :METALHUNK,                  :FEATHERBALL
  r :FEATHERBALL, :FEATHER, :SPARKCOIL,              :WINGBALL
  r :WINGBALL, :FEATHER, :DRAGONEMBER,               :JETBALL
  # two of a kind: one step up
  r :POKEBALL, :POKEBALL,                            :GREATBALL
  r :GREATBALL, :GREATBALL,                          :ULTRABALL
  # Apricorn balls, the old Johto way: a Poké Ball + an Apricorn
  { REDAPRICORN: :LEVELBALL, YELLOWAPRICORN: :MOONBALL, BLUEAPRICORN: :LUREBALL,
    GREENAPRICORN: :FRIENDBALL, PINKAPRICORN: :LOVEBALL, WHITEAPRICORN: :FASTBALL,
    BLACKAPRICORN: :HEAVYBALL, PURPLEAPRICORN: :SPORTBALL
  }.each { |apricorn, ball| r :POKEBALL, apricorn, ball }

  #-----------------------------------------------------------------------------
  # Blood Ball parts (Scabs come from blood bosses)
  #-----------------------------------------------------------------------------
  r :SCABS, :SCABS, :METALHUNK,                      :BLOODBALLTOP
  r :SCABS, :SCABS, :PLASTICS,                       :BLOODBALLBOTTOM
  r :SCABS, :SCABS, :SCABS, :SHINYDUST,              :BLOODSHARD
  r :SCABS, :SCABS, :SCABS, :MYSTICESSENCE,          :BLOODSHARD
  # the long way, from legendary-tier goods (no Scabs): a different mix each part
  r :FUSIONCORE, :STARCORE, :DRAGONEMBER, :MYSTICESSENCE,   :BLOODBALLTOP
  r :VOIDCORE, :ANCIENTSHARD, :DARKSHARD, :MYSTICESSENCE,   :BLOODBALLBOTTOM
  r :VITALNECTAR, :CHAOSGEL, :PRISMSHARD, :STARCORE,        :BLOODSHARD
  r :BLOODBALLTOP, :BLOODBALLBOTTOM, :BLOODSHARD,    :BLOODBALL
  r :SCABS, :PLASTICS,                               :SUPERPOTION

  #-----------------------------------------------------------------------------
  # Medicine
  #-----------------------------------------------------------------------------
  r :FISHSLIME, :PLASTICS,                           :POTION
  r :LEAF, :PLASTICS,                                :POTION
  r :SWEETSAP, :PLASTICS,                            :SUPERPOTION
  r :POTION, :POTION, :FISHSLIME,                    :SUPERPOTION
  r :POTION, :POTION, :POTION,                       :SUPERPOTION
  r :PURPLEGOO, :PLASTICS, :LEAF,                    :HYPERPOTION
  r :SUPERPOTION, :SUPERPOTION, :SWEETSAP,           :HYPERPOTION
  r :SUPERPOTION, :SUPERPOTION, :SUPERPOTION,        :HYPERPOTION
  r :PURPLEGOO, :PLASTICS, :LEAF, :SWEETSAP,         :MAXPOTION
  r :HYPERPOTION, :SWEETSAP, :PIXIEDUST,             :MAXPOTION
  r :HYPERPOTION, :HYPERPOTION, :HYPERPOTION,        :MAXPOTION
  r :MAXPOTION, :FULLHEAL,                           :FULLRESTORE
  # two of a kind: one step up
  r :POTION, :POTION,                                :SUPERPOTION
  r :SUPERPOTION, :SUPERPOTION,                      :HYPERPOTION
  r :HYPERPOTION, :HYPERPOTION,                      :MAXPOTION
  r :REVIVE, :REVIVE,                                :MAXREVIVE
  r :ETHER, :ETHER,                                  :MAXETHER
  r :ELIXIR, :ELIXIR,                                :MAXELIXIR
  r :ETHER, :ETHER, :ETHER,                          :ELIXIR
  r :ENERGYPOWDER, :ENERGYPOWDER,                    :ENERGYROOT
  r :ENERGYROOT, :HEALPOWDER,                        :REVIVALHERB
  r :FULLHEAL, :POTION,                              :HYPERPOTION
  r :FULLHEAL, :SUPERPOTION,                         :MAXPOTION
  r :FULLHEAL, :MAXPOTION, :HYPERPOTION,             q(:FULLRESTORE, 2)
  r :FRESHWATER, :FRESHWATER,                        :SODAPOP
  r :SODAPOP, :SODAPOP,                              :LEMONADE
  r :LEMONADE, :MOOMOOMILK,                          q(:MOOMOOMILK, 2)
  r :POTION, "BERRY",                                :BERRYJUICE
  r :ANTIDOTE, :PARALYZEHEAL,                        :FULLHEAL
  r :BURNHEAL, :ICEHEAL,                             :FULLHEAL
  r :PLASTICS, :SWEETSAP, :PIXIEDUST, :LEAF,         :FULLRESTORE
  r :POLLEN, :PLASTICS,                              :PARALYZEHEAL
  r :GUNPOWDER, :PLASTICS,                           :BURNHEAL
  r :WAX, :PLASTICS,                                 :ICEHEAL
  r :PURPLEGOO, :PLASTICS,                           :ANTIDOTE
  r :MINDGEL, :PLASTICS,                             :AWAKENING
  r "STATUS", "STATUS", "STATUS",                    :FULLHEAL
  r :POLLEN, :GUNPOWDER, :PURPLEGOO, :PLASTICS,      :FULLHEAL
  r :FEATHER, :SWEETSAP, :PLASTICS,                  :REVIVE
  r :GHOSTWRAP, :SWEETSAP, :PLASTICS,                :REVIVE
  r :REVIVE, :REVIVE, :MYSTICESSENCE,                :MAXREVIVE
  r :REVIVE, :SHINYDUST, :SWEETSAP,                  :MAXREVIVE
  r :MAXREVIVE, :FEATHER, :GUNPOWDER, :MYSTICESSENCE, :SACREDASH
  r :MINDGEL, :SWEETSAP,                             :ETHER
  r :LEPPABERRY, :PLASTICS,                          :ETHER
  r :ETHER, :ETHER, :MINDGEL,                        :MAXETHER
  r :ETHER, :ETHER, :SWEETSAP,                       :ELIXIR
  r :ELIXIR, :ELIXIR, :PIXIEDUST,                    :MAXELIXIR
  r :MAXETHER, :MAXETHER, :MAXETHER,                 :MAXELIXIR
  r :ICECRYSTAL, :PLASTICS,                          :FRESHWATER
  r :FRUIT, :PLASTICS,                               :LEMONADE
  r :FRUIT, :FRESHWATER,                             :LEMONADE
  r :FRUIT, :FRUIT, :ICECRYSTAL, :PLASTICS,          q(:LEMONADE, 3)
  r :FRUIT, :PLASTICS, :GUNPOWDER,                   :SODAPOP
  r :FRESHWATER, :GUNPOWDER,                         :SODAPOP
  r :FURTUFT, :SWEETSAP, :PLASTICS,                  :MOOMOOMILK
  r "BERRY", :PLASTICS,                              :BERRYJUICE
  r "BERRY", "BERRY", :PLASTICS,                     q(:BERRYJUICE, 2)
  r :LEAF, :POLLEN,                                  :ENERGYPOWDER
  r :LEAF, :LEAF, :MUSHROOMCAP,                      :ENERGYROOT
  r :POLLEN, :MUSHROOMCAP,                           :HEALPOWDER
  r :LEAF, :MUSHROOMCAP, :PIXIEDUST,                 :REVIVALHERB
  # treats (heal every status)
  r :SAND, :GUNPOWDER, :SWEETSAP,                    :LAVACOOKIE
  r :FRUIT, :SWEETSAP, :ANCIENTSHARD,                :OLDGATEAU
  r :FRUIT, :SWEETSAP, :MUSCLEFIBER,                 :RAGECANDYBAR
  r :ICECRYSTAL, :SWEETSAP, :FURTUFT,                :CASTELIACONE
  r :FRUIT, :SWEETSAP, :PAPER,                       :LUMIOSEGALETTE
  r :SAND, :SWEETSAP, :FRUIT,                        :SHALOURSABLE
  r :FRUIT, :SWEETSAP, :GUNPOWDER,                   :BIGMALASADA
  r :ROCKCHUNK, :FRUIT, :SWEETSAP,                   :PEWTERCRUNCHIES
  # candies
  r :WAX, :FRUIT, :PURPLEGOO, :GHOSTWRAP,            :RARECANDY
  r :SWEETSAP, :FRUIT, :LUCKYCLOVER,                 :RARECANDY
  r :EXPCANDYL, :EXPCANDYL, :MYSTICESSENCE,          :RARECANDY
  r :WAX, :FRUIT, :PURPLEGOO, :MUSCLEFIBER,         :BATTLECANDYS
  r :BATTLECANDYS, :BATTLECANDYS, :BATTLECANDYS,     :BATTLECANDYM
  r :BATTLECANDYM, :BATTLECANDYM, :BATTLECANDYM,     :BATTLECANDYL
  r :SWEETSAP, :FRUIT,                               :EXPCANDYXS
  r :SWEETSAP, :FRUIT, :WAX,                         :EXPCANDYS
  [%i[EXPCANDYXS EXPCANDYS], %i[EXPCANDYS EXPCANDYM], %i[EXPCANDYM EXPCANDYL],
   %i[EXPCANDYL EXPCANDYXL]].each { |a, b| r a, a, a, b }
  # vitamins, PP and EV feathers
  r :MUSCLEFIBER, :MUSCLEFIBER, :SWEETSAP,           :PROTEIN
  r :METALHUNK, :MUSCLEFIBER, :SWEETSAP,             :IRON
  r :BONEBIT, :MINDGEL, :SWEETSAP,                   :CALCIUM
  r :METALHUNK, :MINDGEL, :SWEETSAP,                 :ZINC
  r :FEATHER, :SPARKCOIL, :SWEETSAP,                 :CARBOS
  r :FURTUFT, :FURTUFT, :SWEETSAP,                   :HPUP
  r :MINDGEL, :PIXIEDUST, :SWEETSAP,                 :PPUP
  r :PPUP, :PPUP, :MYSTICESSENCE,                    :PPMAX
  r :PPUP, :PPUP, :PPUP,                             :PPMAX
  r :FEATHER, :FURTUFT,                              q(:HEALTHFEATHER, 2)
  r :FEATHER, :MUSCLEFIBER,                          q(:MUSCLEFEATHER, 2)
  r :FEATHER, :METALHUNK,                            q(:RESISTFEATHER, 2)
  r :FEATHER, :MINDGEL,                              q(:GENIUSFEATHER, 2)
  r :FEATHER, :PIXIEDUST,                            q(:CLEVERFEATHER, 2)
  r :FEATHER, :SPARKCOIL,                            q(:SWIFTFEATHER, 2)
  r :LEAF, :MINDGEL, :SHINYDUST,                     q(:MINTSPRIG, 2)
  r :MINDGEL, :MYSTICESSENCE, :PLASTICS,             :ABILITYCAPSULE
  r :ABILITYCAPSULE, :ABILITYCAPSULE, :MYSTICESSENCE, :STARCORE, :ABILITYPATCH

  #-----------------------------------------------------------------------------
  # Battle items
  #-----------------------------------------------------------------------------
  { MUSCLEFIBER: :XATTACK, ROCKCHUNK: :XDEFENSE, MINDGEL: :XSPATK, PIXIEDUST: :XSPDEF,
    FEATHER: :XSPEED, ICECRYSTAL: :XACCURACY, DARKSHARD: :DIREHIT,
    GHOSTWRAP: :GUARDSPEC }.each { |g, x| r :PAPER, g, x }
  %w[XATTACK XDEFENSE XSPATK XSPDEF XSPEED XACCURACY].each do |x|
    r x.to_sym, x.to_sym, x.to_sym, :"#{x}2"
    r :"#{x}2", :"#{x}2", :"#{x}2", :"#{x}3"
    r :"#{x}3", :"#{x}3", :"#{x}3", :"#{x}6"
  end
  r :DIREHIT, :DIREHIT, :DIREHIT,                    :DIREHIT2
  r :DIREHIT2, :DIREHIT2, :DIREHIT2,                 :DIREHIT3
  r :FURTUFT, :SILKTHREAD, :PLASTICS,                :POKEDOLL
  r :FURTUFT, :FURTUFT,                              :FLUFFYTAIL
  r :PLASTICS, :FEATHER,                             :POKETOY
  { FISHSLIME: :BLUEFLUTE, FRUIT: :REDFLUTE, POLLEN: :YELLOWFLUTE,
    ICECRYSTAL: :WHITEFLUTE, DARKSHARD: :BLACKFLUTE }.each { |g, f| r :SAND, :GUNPOWDER, g, f }
  r :MINDGEL, :SPARKCOIL, :PAPER,                    :ABILITYURGE

  #-----------------------------------------------------------------------------
  # Held items
  #-----------------------------------------------------------------------------
  r :SCALES, :BONEBIT, :FEATHER,                     :QUICKCLAW
  r :ROCKCHUNK, :METALHUNK, :MINDGEL,                :KINGSROCK
  r :SCALES, :BONEBIT, :DARKSHARD,                   :RAZORCLAW
  r :BONEBIT, :BONEBIT, :DARKSHARD,                  :RAZORFANG
  r :FRUIT, :TRASH, :PLASTICS,                       :LEFTOVERS
  r :SCALES, :FISHSLIME, :METALHUNK,                 :SHELLBELL
  r :SILKTHREAD, :MUSCLEFIBER,                       :FOCUSBAND
  r :SILKTHREAD, :SILKTHREAD, :MUSCLEFIBER,          :FOCUSSASH
  r :SILKTHREAD, :MUSCLEFIBER, :MYSTICESSENCE,       :CHOICEBAND
  r :ICECRYSTAL, :METALHUNK, :MYSTICESSENCE,         :CHOICESPECS
  r :SILKTHREAD, :FEATHER, :MYSTICESSENCE,           :CHOICESCARF
  r :DARKSHARD, :MINDGEL, :STARCORE,                 :LIFEORB
  r :PURPLEGOO, :PURPLEGOO, :TRASH,                  :BLACKSLUDGE
  r :GUNPOWDER, :LEAF,                               :CHARCOAL
  r :FISHSLIME, :MINDGEL,                            :MYSTICWATER
  r :FRUIT, :POLLEN,                                 :MIRACLESEED
  r :METALHUNK, :SPARKCOIL,                          :MAGNET
  r :ROCKCHUNK, :METALHUNK,                          :HARDSTONE
  r :ROCKCHUNK, :METALHUNK, :GUNPOWDER,              q(:GUNPOWDER, 3)
  r :ROCKCHUNK, :FEATHER,                            :FLOATSTONE
  r :ROCKCHUNK, :METALHUNK, :BONEBIT,                :ROCKYHELMET
  r :SAND, :SAND,                                    :SOFTSAND
  r :ICECRYSTAL, :ICECRYSTAL,                        :NEVERMELTICE
  r :PAPER, :PAPER, :GHOSTWRAP,                      :SPELLTAG
  r :METALHUNK, :MINDGEL,                            :TWISTEDSPOON
  r :SILKTHREAD, :MUSCLEFIBER, :DARKSHARD,           :BLACKBELT
  r :DARKSHARD, :DARKSHARD, :PLASTICS,               :BLACKGLASSES
  r :FEATHER, :BONEBIT,                              :SHARPBEAK
  r :PURPLEGOO, :BONEBIT,                            :POISONBARB
  r :SILKTHREAD, :SILKTHREAD,                        :SILKSCARF
  r :POLLEN, :SILKTHREAD,                            :SILVERPOWDER
  r :DRAGONEMBER, :BONEBIT,                          :DRAGONFANG
  r :METALHUNK, :METALHUNK, :METALHUNK,              :METALCOAT
  r :FEATHER, :PIXIEDUST, :PIXIEDUST,                :FAIRYFEATHER
  r :POLLEN, :SHINYDUST,                             :BRIGHTPOWDER
  r :ICECRYSTAL, :METALHUNK, :PLASTICS,              :SCOPELENS
  r :ICECRYSTAL, :PLASTICS, :PLASTICS,               :WIDELENS
  r :ICECRYSTAL, :METALHUNK, :SPARKCOIL,             :ZOOMLENS
  r :MUSCLEFIBER, :MUSCLEFIBER, :SILKTHREAD,         :MUSCLEBAND
  r :MINDGEL, :ICECRYSTAL, :PLASTICS,                :WISEGLASSES
  r :MUSCLEFIBER, :SILKTHREAD, :METALHUNK,           :EXPERTBELT
  r :SAND, :MINDGEL,                                 :LIGHTCLAY
  r :ROCKCHUNK, :GUNPOWDER,                          :HEATROCK
  r :ROCKCHUNK, :FISHSLIME,                          :DAMPROCK
  r :ROCKCHUNK, :SAND,                               :SMOOTHROCK
  r :ROCKCHUNK, :ICECRYSTAL,                         :ICYROCK
  r :GUNPOWDER, :DARKSHARD,                          :SMOKEBALL
  r :ROCKCHUNK, :ROCKCHUNK,                          :EVERSTONE
  r :PLASTICS, :PLASTICS,                            :AIRBALLOON
  r :SPARKCOIL, :PLASTICS,                           :EJECTBUTTON
  r :PAPER, :PAPER, :FRUIT,                          :REDCARD
  r :SILKTHREAD, :SPARKCOIL, :PLASTICS,              :EJECTPACK
  r :METALHUNK, :METALHUNK, :ROCKCHUNK,              :IRONBALL
  r :BONEBIT, :PURPLEGOO, :SILKTHREAD,               :STICKYBARB
  r :PURPLEGOO, :PURPLEGOO, :MINDGEL,                :TOXICORB
  r :GUNPOWDER, :GUNPOWDER, :MINDGEL,                :FLAMEORB
  r :LEAF, :ICECRYSTAL,                              :WHITEHERB
  r :LEAF, :MINDGEL,                                 :MENTALHERB
  r :LEAF, :MUSCLEFIBER,                             :POWERHERB
  r :LEAF, :ICECRYSTAL, :MINDGEL,                    :MIRRORHERB
  r :LEAF, :LEAF, :SAND,                             :BIGROOT
  r :SILKTHREAD, :METALHUNK,                         :BINDINGBAND
  r :BONEBIT, :METALHUNK,                            :GRIPCLAW
  r :FISHSLIME, :LEAF,                               :ABSORBBULB
  r :SPARKCOIL, :SPARKCOIL,                          :CELLBATTERY
  r :LEAF, :FISHSLIME, :SHINYDUST,                   :LUMINOUSMOSS
  r :ICECRYSTAL, :ICECRYSTAL, :FURTUFT,              :SNOWBALL
  r :SWEETSAP, :PLASTICS, :MINDGEL,                  :THROATSPRAY
  r :SCALES, :SCALES,                                :SHEDSHELL
  r :PAPER, :PIXIEDUST, :GHOSTWRAP,                  :CLEANSETAG
  r :METALHUNK, :PIXIEDUST,                          :SOOTHEBELL
  r :METALHUNK, :LUCKYCLOVER, :SHINYDUST,            :AMULETCOIN
  r :LUCKYCLOVER, :LUCKYCLOVER, :SWEETSAP, :FURTUFT, :LUCKYEGG
  r :SHINYDUST, :ROCKCHUNK, :MYSTICESSENCE,          :EVIOLITE
  r :SILKTHREAD, :METALHUNK, :MUSCLEFIBER, :DARKSHARD, :ASSAULTVEST
  r :PAPER, :MINDGEL, :MUSCLEFIBER,                  :WEAKNESSPOLICY
  r :PLASTICS, :METALHUNK, :SILKTHREAD,              :UTILITYUMBRELLA
  r :FURTUFT, :SCALES, :SILKTHREAD,                  :HEAVYDUTYBOOTS
  r :FURTUFT, :FURTUFT, :SILKTHREAD,                 :PROTECTIVEPADS
  r :ICECRYSTAL, :PLASTICS, :SILKTHREAD,             :SAFETYGOGGLES

  #-----------------------------------------------------------------------------
  # Evolution items
  #-----------------------------------------------------------------------------
  { GUNPOWDER: :FIRESTONE, FISHSLIME: :WATERSTONE, SPARKCOIL: :THUNDERSTONE,
    LEAF: :LEAFSTONE, PIXIEDUST: :MOONSTONE, FRUIT: :SUNSTONE, ICECRYSTAL: :ICESTONE,
    DARKSHARD: :DUSKSTONE, MINDGEL: :DAWNSTONE, SHINYDUST: :SHINYSTONE
  }.each { |g, stone| r :ROCKCHUNK, :SHINYDUST, g, stone }
  r :PLASTICS, :SPARKCOIL, :PAPER,                   :UPGRADE
  r :UPGRADE, :DARKSHARD, :PLASTICS,                 :DUBIOUSDISC
  r :SPARKCOIL, :SPARKCOIL, :METALHUNK,              :ELECTIRIZER
  r :GUNPOWDER, :GUNPOWDER, :METALHUNK,              :MAGMARIZER
  r :ROCKCHUNK, :ROCKCHUNK, :METALHUNK,              :PROTECTOR
  r :GHOSTWRAP, :GHOSTWRAP, :SILKTHREAD,             :REAPERCLOTH
  r :SCALES, :SCALES, :DRAGONEMBER,                  :DRAGONSCALE
  r :SCALES, :SHINYDUST, :FISHSLIME,                 :PRISMSCALE
  r :SCALES, :FISHSLIME, :PIXIEDUST,                 :DEEPSEASCALE
  r :BONEBIT, :FISHSLIME, :SCALES,                   :DEEPSEATOOTH
  r :ROCKCHUNK, :SWEETSAP,                           :OVALSTONE
  r :POLLEN, :SWEETSAP, :SILKTHREAD,                 :SACHET
  r :SWEETSAP, :SWEETSAP, :FURTUFT,                  :WHIPPEDDREAM
  r :SPARKCOIL, :SILKTHREAD, :MYSTICESSENCE,         :LINKINGCORD
  r :FRUIT, :FRUIT, :DRAGONEMBER,                    :TARTAPPLE
  r :FRUIT, :DRAGONEMBER, :SWEETSAP,                 :SWEETAPPLE
  r :FRUIT, :DRAGONEMBER, :HONEY,                    :SYRUPYAPPLE

  #-----------------------------------------------------------------------------
  # Cards, valuables, recycling and the rest
  #-----------------------------------------------------------------------------
  r :PLASTICS, :PAPER,                               q(:TCGPACK, 1)
  r :PLASTICS, :PAPER, :PAPER,                       :BOOSTERPACK
  r :PLASTICS, :PAPER, :MYSTICESSENCE,               :LEGENDPACK
  r :WAX, :GUNPOWDER,                                q(:PLASTICS, 2)
  r :TRASH, :GUNPOWDER,                              :PLASTICS
  r :TRASH, :TRASH, :TRASH,                          :PLASTICS
  r :LEAF, :LEAF,                                    :PAPER
  r :SAND, :SPARKCOIL,                               :GUNPOWDER
  r :METALHUNK, :SHINYDUST, :SHINYDUST,              :NUGGET
  r :NUGGET, :NUGGET, :NUGGET,                       :BIGNUGGET
  r :FISHSLIME, :SHINYDUST,                          :PEARL
  r :PEARL, :PEARL, :PEARL,                          :BIGPEARL
  r :STARCORE, :SHINYDUST,                           q(:STARPIECE, 2)
  r :MUSHROOMCAP, :MUSHROOMCAP,                      :TINYMUSHROOM
  r :TINYMUSHROOM, :TINYMUSHROOM, :TINYMUSHROOM,     :BIGMUSHROOM
  r :BIGMUSHROOM, :BIGMUSHROOM, :PIXIEDUST,          :BALMMUSHROOM
  r :SWEETSAP, :POLLEN,                              :HONEY
  r :SCALES, :PIXIEDUST, :SWEETSAP,                  :HEARTSCALE
  r :PURPLEGOO, :GUNPOWDER,                          :REPEL
  r :REPEL, :REPEL, :PURPLEGOO,                      :SUPERREPEL
  r :SUPERREPEL, :SUPERREPEL, :PURPLEGOO,            :MAXREPEL
  r :REPEL, :REPEL,                                  :SUPERREPEL
  r :SUPERREPEL, :SUPERREPEL,                        :MAXREPEL
  r :REPEL, :REPEL, :REPEL,                          :MAXREPEL
  # Nectars: a Potion + a Repel, colored by an Apricorn or a Berry
  { REDAPRICORN:    :REDNECTAR,    CHERIBERRY:  :REDNECTAR,    LEPPABERRY: :REDNECTAR,
    YELLOWAPRICORN: :YELLOWNECTAR, ASPEARBERRY: :YELLOWNECTAR, SITRUSBERRY: :YELLOWNECTAR,
    PINKAPRICORN:   :PINKNECTAR,   PECHABERRY:  :PINKNECTAR,   MAGOBERRY: :PINKNECTAR,
    PURPLEAPRICORN: :PURPLENECTAR, CHESTOBERRY: :PURPLENECTAR, WIKIBERRY: :PURPLENECTAR
  }.each { |color, nectar| r :POTION, :REPEL, color, nectar }
  r :ANCIENTSHARD, :METALHUNK,                       :RELICCOPPER
  r :ANCIENTSHARD, :METALHUNK, :METALHUNK,           :RELICSILVER
  r :ANCIENTSHARD, :METALHUNK, :SHINYDUST,           :RELICGOLD
  r :ANCIENTSHARD, :BONEBIT,                         :RAREBONE

  #=============================================================================
  # Grown things: Berries (artificial, but they work just the same)
  #   the easy way: a Synth Seed + one good picks the Berry
  #   the plain way: doubled-up goods and simple mixes
  #=============================================================================
  STAT_BERRIES   = %i[FIGYBERRY WIKIBERRY MAGOBERRY AGUAVBERRY IAPAPABERRY]
  FLAVOR_BERRIES = %i[RAZZBERRY BLUKBERRY NANABBERRY WEPEARBERRY PINAPBERRY]
  EV_BERRIES     = %i[POMEGBERRY KELPSYBERRY QUALOTBERRY HONDEWBERRY GREPABERRY TAMATOBERRY]
  BIG_BERRIES    = %i[CORNNBERRY MAGOSTBERRY RABUTABERRY NOMELBERRY SPELONBERRY PAMTREBERRY
                      WATMELBERRY DURINBERRY BELUEBERRY]
  COMMON_BERRIES = %i[ORANBERRY ORANBERRY ORANBERRY SITRUSBERRY CHERIBERRY CHESTOBERRY PECHABERRY
                      RAWSTBERRY ASPEARBERRY LEPPABERRY PERSIMBERRY]

  r :LEAF, :POLLEN, :PLASTICS,                       :SYNTHSEED
  r :FRUIT, :LEAF, :SAND,                            :SYNTHSEED
  r :FRUIT, :FRUIT, :POLLEN,                         q(:SYNTHSEED, 2)
  r "BERRY", :SAND,                                  :SYNTHSEED      # plant a Berry's seed
  { FISHSLIME: :ORANBERRY, SWEETSAP: :SITRUSBERRY, POLLEN: :CHERIBERRY, MINDGEL: :CHESTOBERRY,
    PURPLEGOO: :PECHABERRY, GUNPOWDER: :RAWSTBERRY, ICECRYSTAL: :ASPEARBERRY, WAX: :LEPPABERRY,
    PIXIEDUST: :PERSIMBERRY, SHINYDUST: :LUMBERRY, MUSCLEFIBER: :LIECHIBERRY, ROCKCHUNK: :GANLONBERRY,
    FEATHER: :SALACBERRY, SPARKCOIL: :PETAYABERRY, SILKTHREAD: :APICOTBERRY, STARCORE: :STARFBERRY,
    LUCKYCLOVER: :LANSATBERRY }.each { |g, b| r :SYNTHSEED, g, b }
  r :SYNTHSEED, :TRASH,                              odds([:ORANBERRY, 40, 1], [:TRASH, 30, 1], [:PECHABERRY, 15, 1], [:CHERIBERRY, 15, 1])
  r :SYNTHSEED, :SYNTHSEED,                          :ORANBERRY
  r :SYNTHSEED, :SYNTHSEED, :SYNTHSEED,              q(:SITRUSBERRY, 2)
  # flavors: spicy Gunpowder, dry Sand, sweet Sweet Sap, bitter Leaf, sour Purple Goo
  FLAVOR_GOODS = %i[GUNPOWDER SAND SWEETSAP LEAF PURPLEGOO]
  STAT_BERRIES.zip(FLAVOR_GOODS).each   { |b, g| r :SYNTHSEED, :FRUIT, g, b }   # Figy Wiki Mago Aguav Iapapa
  FLAVOR_BERRIES.zip(FLAVOR_GOODS).each { |b, g| r :SYNTHSEED, :PAPER, g, b }   # Razz Bluk Nanab Wepear Pinap
  # EV Berries: the stat's good (HP Fur Tuft, Atk Muscle Fiber, Def Rock Chunk, SpA Mind Gel, SpD Pixie Dust, Spe Feather)
  EV_BERRIES.zip(%i[FURTUFT MUSCLEFIBER ROCKCHUNK MINDGEL PIXIEDUST FEATHER]).each { |b, g| r :SYNTHSEED, :BONEBIT, g, b }
  # the big ones
  BIG_BERRIES.zip(%i[POLLEN FRUIT LEAF PURPLEGOO GUNPOWDER SAND FISHSLIME ROCKCHUNK DARKSHARD]).each { |b, g| r :SYNTHSEED, :FURTUFT, g, b }
  r :SYNTHSEED, :ANCIENTSHARD, :ROCKCHUNK,           :KEEBERRY        # hit physically: Defense up
  r :SYNTHSEED, :ANCIENTSHARD, :MINDGEL,             :MARANGABERRY    # hit specially: Sp. Def up
  { SHINYDUST: :ENIGMABERRY, ICECRYSTAL: :MICLEBERRY, FEATHER: :CUSTAPBERRY,
    BONEBIT: :JABOCABERRY, MINDGEL: :ROWAPBERRY }.each { |g, b| r :SYNTHSEED, :MYSTICESSENCE, g, b }
  # type-resist Berries: two seeds and the type's good
  { GUNPOWDER: :OCCABERRY, FISHSLIME: :PASSHOBERRY, SPARKCOIL: :WACANBERRY, LEAF: :RINDOBERRY,
    ICECRYSTAL: :YACHEBERRY, MUSCLEFIBER: :CHOPLEBERRY, PURPLEGOO: :KEBIABERRY, SAND: :SHUCABERRY,
    FEATHER: :COBABERRY, MINDGEL: :PAYAPABERRY, POLLEN: :TANGABERRY, ROCKCHUNK: :CHARTIBERRY,
    GHOSTWRAP: :KASIBBERRY, DRAGONEMBER: :HABANBERRY, DARKSHARD: :COLBURBERRY, METALHUNK: :BABIRIBERRY,
    PIXIEDUST: :ROSELIBERRY, FURTUFT: :CHILANBERRY }.each { |g, b| r :SYNTHSEED, :SYNTHSEED, g, b }
  # the plain way
  r :FRUIT, :FRUIT,                                  :ORANBERRY
  r :FRUIT, :FRUIT, :FRUIT,                          q(:SITRUSBERRY, 2)
  r :FRUIT, :LEAF,                                   :AGUAVBERRY
  r :FRUIT, :SAND,                                   :BLUKBERRY
  r :FRUIT, :FISHSLIME,                              q(:ORANBERRY, 2)
  r :FRUIT, :ICECRYSTAL,                             :ASPEARBERRY
  r :FRUIT, :MINDGEL,                                :CHESTOBERRY
  r :FRUIT, :ROCKCHUNK, :ROCKCHUNK,                  :GANLONBERRY
  r :LEAF, :LEAF, :FRUIT,                            :POMEGBERRY
  r :PURPLEGOO, :PURPLEGOO,                          :PECHABERRY
  r :PURPLEGOO, :ROCKCHUNK, :ROCKCHUNK,              :CHARTIBERRY
  r :FISHSLIME, :FISHSLIME,                          :ORANBERRY
  r :POLLEN, :POLLEN,                                :CHERIBERRY
  r :GUNPOWDER, :GUNPOWDER,                          :RAWSTBERRY
  r :WAX, :WAX,                                      :LEPPABERRY
  r :SWEETSAP, :SWEETSAP,                            :SITRUSBERRY
  r :MINDGEL, :MINDGEL,                              :PAYAPABERRY
  r :GHOSTWRAP, :GHOSTWRAP,                          :KASIBBERRY
  r :DARKSHARD, :DARKSHARD,                          :COLBURBERRY
  r :PIXIEDUST, :PIXIEDUST,                          :ROSELIBERRY
  r :FEATHER, :FEATHER,                              :COBABERRY
  r :MUSCLEFIBER, :MUSCLEFIBER,                      :CHOPLEBERRY
  r :DRAGONEMBER, :DRAGONEMBER,                      :HABANBERRY
  r :BONEBIT, :BONEBIT,                              :THICKCLUB
  r "BERRY", "BERRY", "BERRY",                       q(:ORANBERRY, 3)
  r "BERRY", "BERRY", :SHINYDUST,                    :LUMBERRY
  r "BERRY", :FRUIT,                                 q(:BERRYJUICE, 2)

  #=============================================================================
  # Apricorns: a Synth Shell + a good colors it
  #=============================================================================
  APRICORNS = %i[REDAPRICORN YELLOWAPRICORN BLUEAPRICORN GREENAPRICORN PINKAPRICORN
                 WHITEAPRICORN BLACKAPRICORN PURPLEAPRICORN]
  r :PLASTICS, :WAX, :LEAF,                          :SYNTHSHELL
  r :PLASTICS, :PLASTICS, :WAX, :LEAF,               q(:SYNTHSHELL, 2)
  r :WAX, :BONEBIT, :LEAF,                           :SYNTHSHELL
  r "BALL", :LEAF, :LEAF,                            :SYNTHSHELL      # an old ball, grown over
  { GUNPOWDER: :REDAPRICORN, FRUIT: :REDAPRICORN, SPARKCOIL: :YELLOWAPRICORN, POLLEN: :YELLOWAPRICORN,
    FISHSLIME: :BLUEAPRICORN, ICECRYSTAL: :WHITEAPRICORN, LEAF: :GREENAPRICORN, PIXIEDUST: :PINKAPRICORN,
    SWEETSAP: :PINKAPRICORN, PAPER: :WHITEAPRICORN, DARKSHARD: :BLACKAPRICORN, GHOSTWRAP: :BLACKAPRICORN,
    PURPLEGOO: :PURPLEAPRICORN, MINDGEL: :PURPLEAPRICORN }.each { |g, a| r :SYNTHSHELL, g, a }
  r :SYNTHSHELL, :TRASH,                             odds([:TRASH, 50, 1], *APRICORNS.map { |a| [a, 6, 1] })
  r :FRUIT, :WAX, :WAX,                              q(:REDAPRICORN, 2)
  r :FRUIT, :BONEBIT,                                :WHITEAPRICORN

  #=============================================================================
  # Mints: a Mint Sprig + 2 of the good for the stat it raises + 1 for the stat
  # it lowers. Attack: Muscle Fiber, Defense: Rock Chunk, Sp. Atk: Mind Gel,
  # Sp. Def: Pixie Dust, Speed: Feather.  Sprig + 1 good: a mint raising it.
  #=============================================================================
  r :LEAF, :ICECRYSTAL, :SWEETSAP,                   :MINTSPRIG
  r :LEAF, :LEAF, :ICECRYSTAL,                       :MINTSPRIG
  r :LEAF, :PIXIEDUST, :SWEETSAP,                    :MINTSPRIG
  r :LUCKYCLOVER, :ICECRYSTAL,                       q(:MINTSPRIG, 3)
  STAT_GOODS = { ATTACK: :MUSCLEFIBER, DEFENSE: :ROCKCHUNK, SPECIAL_ATTACK: :MINDGEL,
                 SPECIAL_DEFENSE: :PIXIEDUST, SPEED: :FEATHER }
  NATURE_MINTS = {
    LONELYMINT: %i[ATTACK DEFENSE], ADAMANTMINT: %i[ATTACK SPECIAL_ATTACK], NAUGHTYMINT: %i[ATTACK SPECIAL_DEFENSE],
    BRAVEMINT: %i[ATTACK SPEED], BOLDMINT: %i[DEFENSE ATTACK], IMPISHMINT: %i[DEFENSE SPECIAL_ATTACK],
    LAXMINT: %i[DEFENSE SPECIAL_DEFENSE], RELAXEDMINT: %i[DEFENSE SPEED], MODESTMINT: %i[SPECIAL_ATTACK ATTACK],
    MILDMINT: %i[SPECIAL_ATTACK DEFENSE], RASHMINT: %i[SPECIAL_ATTACK SPECIAL_DEFENSE], QUIETMINT: %i[SPECIAL_ATTACK SPEED],
    CALMMINT: %i[SPECIAL_DEFENSE ATTACK], GENTLEMINT: %i[SPECIAL_DEFENSE DEFENSE], CAREFULMINT: %i[SPECIAL_DEFENSE SPECIAL_ATTACK],
    SASSYMINT: %i[SPECIAL_DEFENSE SPEED], TIMIDMINT: %i[SPEED ATTACK], HASTYMINT: %i[SPEED DEFENSE],
    JOLLYMINT: %i[SPEED SPECIAL_ATTACK], NAIVEMINT: %i[SPEED SPECIAL_DEFENSE]
  }
  NATURE_MINTS.each do |mint, (up, down)|
    r :MINTSPRIG, STAT_GOODS[up], STAT_GOODS[up], STAT_GOODS[down], mint
  end
  # Sprig + one good: the favorite mint raising that stat
  { MUSCLEFIBER: :ADAMANTMINT, ROCKCHUNK: :IMPISHMINT, MINDGEL: :MODESTMINT,
    PIXIEDUST: :CAREFULMINT, FEATHER: :JOLLYMINT }.each { |g, m| r :MINTSPRIG, g, m }
  r :MINTSPRIG, :SHINYDUST,                          :SERIOUSMINT
  r :MINTSPRIG, :TRASH,                              odds([:TRASH, 60, 1], [:MINTSPRIG, 40, 1])

  #=============================================================================
  # Craft-only goods (no Pokémon drops these) and what they make together
  #=============================================================================
  # Super Trash: trash, squashed down. It's got gold in it... sometimes
  r :TRASH, :TRASH, :TRASH, :TRASH,                  :SUPERTRASH
  r :TRASH, :TRASH, :PURPLEGOO,                      :SUPERTRASH
  r :TRASH, :TRASH, :ROCKCHUNK,                      :SUPERTRASH
  r :SUPERTRASH, :METALHUNK,                         odds([:NUGGET, 55, 1], [:GOLDNUGGET, 10, 1], [:TRASH, 35, 2])
  r :SUPERTRASH, :SHINYDUST,                         odds([:NUGGET, 45, 1], [:STARDUST, 25, 1], [:GOLDNUGGET, 15, 1], [:TRASH, 15, 1])
  r :SUPERTRASH, :SUPERTRASH,                        odds([:NUGGET, 40, 2], [:BIGNUGGET, 15, 1], [:GOLDNUGGET, 15, 1], [:TRASH, 30, 4])
  r :SUPERTRASH, :ALLOYINGOT,                        odds([:NUGGET, 50, 2], [:GOLDNUGGET, 30, 1], [:BIGNUGGET, 20, 1])
  r :SUPERTRASH, :LUCKYCLOVER,                       odds([:GOLDNUGGET, 50, 1], [:BIGNUGGET, 30, 1], [:NUGGET, 20, 2])
  r :SUPERTRASH, :FISHSLIME,                         odds([:PEARL, 50, 1], [:BIGPEARL, 10, 1], [:TRASH, 40, 2])
  r :SUPERTRASH, :ROCKCHUNK,                         odds([:NUGGET, 35, 1], [:HARDSTONE, 20, 1], [:STARDUST, 15, 1], [:TRASH, 30, 2])
  r :SUPERTRASH, :TRASH,                             odds([:NUGGET, 30, 1], [:TRASH, 60, 3], [:GOLDNUGGET, 10, 1])
  r :SUPERTRASH, "ANY",                              odds([:NUGGET, 40, 1], [:TRASH, 45, 2], [:PLASTICS, 10, 2], [:GOLDNUGGET, 5, 1])
  r :SUPERTRASH, "ANY", "ANY",                       odds([:NUGGET, 35, 1], [:TRASH, 45, 3], [:METALHUNK, 12, 2], [:GOLDNUGGET, 8, 1])
  r :NUGGET, :NUGGET, :SHINYDUST,                    :GOLDNUGGET
  r :GOLDNUGGET, :GOLDNUGGET,                        :BIGNUGGET
  # Alloy Ingot
  r :METALHUNK, :METALHUNK, :SAND,                   :ALLOYINGOT
  r :METALHUNK, :METALHUNK, :GUNPOWDER,              :ALLOYINGOT
  r :METALHUNK, :METALHUNK, :METALHUNK, :METALHUNK,  q(:ALLOYINGOT, 2)
  r :ALLOYINGOT, :POKEBALL,                          q(:GREATBALL, 2)
  r :ALLOYINGOT, :GREATBALL,                         q(:ULTRABALL, 2)
  r :ALLOYINGOT, :SPARKCOIL, :PLASTICS,              q(:ULTRABALL, 2)
  r :ALLOYINGOT, :ALLOYINGOT,                        :METALCOAT
  r :ALLOYINGOT, :MUSCLEFIBER, :SILKTHREAD,          :ASSAULTVEST
  r :ALLOYINGOT, :BONEBIT,                           :ROCKYHELMET
  # Amber Resin
  r :WAX, :SWEETSAP,                                 :AMBERRESIN
  r :WAX, :WAX, :SWEETSAP,                           q(:AMBERRESIN, 2)
  r :AMBERRESIN, :ANCIENTSHARD,                      :OLDAMBER
  r :AMBERRESIN, :FRUIT,                             q(:HONEY, 2)
  r :AMBERRESIN, :SILKTHREAD,                        :STICKYBARB
  r :AMBERRESIN, :PLASTICS,                          q(:PLASTICS, 3)
  r :AMBERRESIN, :AMBERRESIN,                        q(:HONEY, 3)
  # Prism Shard and Stardust
  r :ICECRYSTAL, :SHINYDUST,                         :PRISMSHARD
  r :SAND, :SAND, :SHINYDUST,                        :PRISMSHARD
  r :SHINYDUST, :SAND,                               :STARDUST
  r :PRISMSHARD, :SAND,                              q(:STARDUST, 2)
  r :STARPIECE, :ROCKCHUNK,                          q(:STARDUST, 3)
  r :STARDUST, :STARDUST, :STARCORE,                 :COMETSHARD
  r :STARDUST, :STARDUST, :STARDUST,                 :STARPIECE
  r :PRISMSHARD, :PRISMSHARD,                        :STARPIECE
  r :PRISMSHARD, :FISHSLIME,                         q(:PEARL, 2)
  r :PRISMSHARD, :ICECRYSTAL,                        :NEVERMELTICE
  r :PRISMSHARD, :PLASTICS,                          :WIDELENS
  # Vital Nectar
  r :SWEETSAP, :FRUIT, :POLLEN,                      :VITALNECTAR
  r :AMBERRESIN, :FRUIT, :POLLEN,                    q(:VITALNECTAR, 2)
  r :VITALNECTAR, :PLASTICS,                         :FULLRESTORE
  r :VITALNECTAR, :FEATHER,                          :MAXREVIVE
  r :VITALNECTAR, :MINDGEL,                          :MAXELIXIR
  r :VITALNECTAR, :VITALNECTAR,                      q(:FULLRESTORE, 2)
  r :VITALNECTAR, :SYNTHSEED,                        :LUMBERRY
  # Chaos Gel: you never quite know
  r :PURPLEGOO, :MINDGEL, :PIXIEDUST,                :CHAOSGEL
  r :SUPERTRASH, :PURPLEGOO, :MINDGEL,               q(:CHAOSGEL, 2)
  r :CHAOSGEL, :CHAOSGEL,                            :ABILITYCAPSULE
  r :CHAOSGEL, "ANY",                                odds([:SUPERTRASH, 25, 1], [:TRASH, 25, 1], [:NUGGET, 15, 1], [:PPUP, 12, 1],
                                                          [:RARECANDY, 10, 1], [:MINTSPRIG, 8, 1], [:ABILITYCAPSULE, 5, 1])
  r :CHAOSGEL, "BALL",                               :DREAMBALL
  # Void Core
  r :DARKSHARD, :GHOSTWRAP, :MYSTICESSENCE,          :VOIDCORE
  r :DARKSHARD, :DARKSHARD, :GHOSTWRAP, :SHINYDUST,  :VOIDCORE
  r :VOIDCORE, :DARKSHARD,                           :DUSKSTONE
  r :VOIDCORE, :GHOSTWRAP,                           :REAPERCLOTH
  r :VOIDCORE, "BALL",                               q(:DUSKBALL, 4)
  # Fusion Core: the top of the tree
  r :STARCORE, :MYSTICESSENCE,                       :FUSIONCORE
  r :PRISMSHARD, :PRISMSHARD, :STARCORE,             :FUSIONCORE
  r :VOIDCORE, :PRISMSHARD, :MYSTICESSENCE,          :FUSIONCORE
  r :FUSIONCORE, :ALLOYINGOT, :PRISMSHARD,           :MASTERBALL
  r :FUSIONCORE, :ULTRABALL,                         :MASTERBALL
  r :FUSIONCORE, :VOIDCORE,                          q(:PPMAX, 2)
  r :FUSIONCORE, :VITALNECTAR,                       q(:RARECANDY, 3)
  r :FUSIONCORE, :SUPERTRASH,                        odds([:GOLDNUGGET, 60, 2], [:BIGNUGGET, 40, 2])
  #-----------------------------------------------------------------------------
  # The Ghost Ball and the urges (high tier)
  #-----------------------------------------------------------------------------
  r :VOIDCORE, :GHOSTWRAP, "BALL",                   :GHOSTBALL
  r :GHOSTWRAP, :GHOSTWRAP, :GHOSTWRAP, :MYSTICESSENCE, :GHOSTBALL
  r :GHOSTBALL, :GHOSTBALL,                          :SUPERGHOSTBALL
  r :CHAOSGEL, :MINDGEL,                             q(:ABILITYURGE, 2)
  r :CHAOSGEL, :SWEETSAP,                            q(:ITEMURGE, 2)
  r :CHAOSGEL, :SAND,                                q(:ITEMDROP, 2)
  r :CHAOSGEL, :ICECRYSTAL,                          q(:RESETURGE, 2)
  r :VOIDCORE, :MINDGEL,                             q(:ABILITYURGE, 2)
  r :FUSIONCORE, :CHAOSGEL,                          :ABILITYPATCH
  #-----------------------------------------------------------------------------
  # TMs: Blank Disc + the move type's good + a tier good
  #   status moves: a common good  ·  under 70 power: a common good
  #   70-99 power: Alloy/Prism/Amber/Shiny Dust...  ·  100+: Fusion/Void Core, Chaos Gel...
  #-----------------------------------------------------------------------------
  r :PLASTICS, :SPARKCOIL, :METALHUNK,               :BLANKDISC
  r :PLASTICS, :PLASTICS, :SPARKCOIL,                q(:BLANKDISC, 2)
  r :ALLOYINGOT, :PLASTICS,                          q(:BLANKDISC, 3)
  r :BLANKDISC, :MUSCLEFIBER, :FUSIONCORE, :TM01   # Focus Punch (high)
  r :BLANKDISC, :SCALES, :ALLOYINGOT, :TM02   # Dragon Claw (mid)
  r :BLANKDISC, :FISHSLIME, :METALHUNK, :TM03   # Water Pulse (low)
  r :BLANKDISC, :MINDGEL, :PAPER, :TM04   # Calm Mind (status)
  r :BLANKDISC, :FURTUFT, :PAPER, :TM05   # Roar (status)
  r :BLANKDISC, :PURPLEGOO, :PAPER, :TM06   # Toxic (status)
  r :BLANKDISC, :ICECRYSTAL, :PAPER, :TM07   # Hail (status)
  r :BLANKDISC, :MUSCLEFIBER, :PAPER, :TM08   # Bulk Up (status)
  r :BLANKDISC, :LEAF, :METALHUNK, :TM09   # Bullet Seed (low)
  r :BLANKDISC, :FURTUFT, :WAX, :TM10   # Work Up (status)
  r :BLANKDISC, :GUNPOWDER, :PAPER, :TM11   # Sunny Day (status)
  r :BLANKDISC, :DARKSHARD, :PAPER, :TM12   # Taunt (status)
  r :BLANKDISC, :ICECRYSTAL, :ALLOYINGOT, :TM13   # Ice Beam (mid)
  r :BLANKDISC, :ICECRYSTAL, :FUSIONCORE, :TM14   # Blizzard (high)
  r :BLANKDISC, :FURTUFT, :FUSIONCORE, :TM15   # Hyper Beam (high)
  r :BLANKDISC, :MINDGEL, :WAX, :TM16   # Light Screen (status)
  r :BLANKDISC, :FURTUFT, :POLLEN, :TM17   # Protect (status)
  r :BLANKDISC, :FISHSLIME, :PAPER, :TM18   # Rain Dance (status)
  r :BLANKDISC, :LEAF, :ALLOYINGOT, :TM19   # Giga Drain (mid)
  r :BLANKDISC, :FURTUFT, :LEAF, :TM20   # Safeguard (status)
  r :BLANKDISC, :PIXIEDUST, :ALLOYINGOT, :TM21   # Dazzling Gleam (mid)
  r :BLANKDISC, :LEAF, :FUSIONCORE, :TM22   # Solar Beam (high)
  r :BLANKDISC, :METALHUNK, :FUSIONCORE, :TM23   # Iron Tail (high)
  r :BLANKDISC, :SPARKCOIL, :ALLOYINGOT, :TM24   # Thunderbolt (mid)
  r :BLANKDISC, :SPARKCOIL, :FUSIONCORE, :TM25   # Thunder (high)
  r :BLANKDISC, :SAND, :FUSIONCORE, :TM26   # Earthquake (high)
  r :BLANKDISC, :MUSCLEFIBER, :METALHUNK, :TM27   # Low Sweep (low)
  r :BLANKDISC, :SAND, :ALLOYINGOT, :TM28   # Dig (mid)
  r :BLANKDISC, :MINDGEL, :ALLOYINGOT, :TM29   # Psychic (mid)
  r :BLANKDISC, :GHOSTWRAP, :ALLOYINGOT, :TM30   # Shadow Ball (mid)
  r :BLANKDISC, :MUSCLEFIBER, :ALLOYINGOT, :TM31   # Brick Break (mid)
  r :BLANKDISC, :FURTUFT, :SAND, :TM32   # Double Team (status)
  r :BLANKDISC, :MINDGEL, :POLLEN, :TM33   # Reflect (status)
  r :BLANKDISC, :SPARKCOIL, :METALHUNK, :TM34   # Shock Wave (low)
  r :BLANKDISC, :GUNPOWDER, :ALLOYINGOT, :TM35   # Flamethrower (mid)
  r :BLANKDISC, :PURPLEGOO, :ALLOYINGOT, :TM36   # Sludge Bomb (mid)
  r :BLANKDISC, :ROCKCHUNK, :PAPER, :TM37   # Sandstorm (status)
  r :BLANKDISC, :GUNPOWDER, :FUSIONCORE, :TM38   # Fire Blast (high)
  r :BLANKDISC, :ROCKCHUNK, :METALHUNK, :TM39   # Rock Tomb (low)
  r :BLANKDISC, :FEATHER, :METALHUNK, :TM40   # Aerial Ace (low)
  r :BLANKDISC, :DARKSHARD, :WAX, :TM41   # Torment (status)
  r :BLANKDISC, :FURTUFT, :ALLOYINGOT, :TM42   # Facade (mid)
  r :BLANKDISC, :SPARKCOIL, :PRISMSHARD, :TM43   # Volt Switch (mid)
  r :BLANKDISC, :MINDGEL, :LEAF, :TM44   # Rest (status)
  r :BLANKDISC, :FURTUFT, :MUSHROOMCAP, :TM45   # Attract (status)
  r :BLANKDISC, :DARKSHARD, :METALHUNK, :TM46   # Thief (low)
  r :BLANKDISC, :METALHUNK, :ALLOYINGOT, :TM47   # Steel Wing (mid)
  r :BLANKDISC, :MINDGEL, :FURTUFT, :TM48   # Skill Swap (status)
  r :BLANKDISC, :FISHSLIME, :ALLOYINGOT, :TM49   # Scald (mid)
  r :BLANKDISC, :GUNPOWDER, :VOIDCORE, :TM50   # Overheat (high)
  r :BLANKDISC, :FEATHER, :PAPER, :TM51   # Roost (status)
  r :BLANKDISC, :MUSCLEFIBER, :VOIDCORE, :TM52   # Focus Blast (high)
  r :BLANKDISC, :LEAF, :PRISMSHARD, :TM53   # Energy Ball (mid)
  r :BLANKDISC, :FURTUFT, :METALHUNK, :TM54   # False Swipe (low)
  r :BLANKDISC, :FISHSLIME, :ROCKCHUNK, :TM55   # Brine (low)
  r :BLANKDISC, :DARKSHARD, :ALLOYINGOT, :TM56   # Fling (mid)
  r :BLANKDISC, :SPARKCOIL, :ROCKCHUNK, :TM57   # Charge Beam (low)
  r :BLANKDISC, :FURTUFT, :FEATHER, :TM58   # Endure (status)
  r :BLANKDISC, :SCALES, :PRISMSHARD, :TM59   # Dragon Pulse (mid)
  r :BLANKDISC, :MUSCLEFIBER, :PRISMSHARD, :TM60   # Drain Punch (mid)
  r :BLANKDISC, :GUNPOWDER, :WAX, :TM61   # Will-O-Wisp (status)
  r :BLANKDISC, :POLLEN, :ALLOYINGOT, :TM62   # Bug Buzz (mid)
  r :BLANKDISC, :DARKSHARD, :POLLEN, :TM63   # Nasty Plot (status)
  r :BLANKDISC, :FURTUFT, :VOIDCORE, :TM64   # Explosion (high)
  r :BLANKDISC, :GHOSTWRAP, :PRISMSHARD, :TM65   # Shadow Claw (mid)
  r :BLANKDISC, :DARKSHARD, :ROCKCHUNK, :TM66   # Payback (low)
  r :BLANKDISC, :FURTUFT, :BONEBIT, :TM67   # Recycle (status)
  r :BLANKDISC, :FURTUFT, :CHAOSGEL, :TM68   # Giga Impact (high)
  r :BLANKDISC, :ROCKCHUNK, :WAX, :TM69   # Rock Polish (status)
  r :BLANKDISC, :FURTUFT, :FISHSLIME, :TM70   # Flash (status)
  r :BLANKDISC, :ROCKCHUNK, :FUSIONCORE, :TM71   # Stone Edge (high)
  r :BLANKDISC, :ICECRYSTAL, :METALHUNK, :TM72   # Avalanche (low)
  r :BLANKDISC, :SPARKCOIL, :PAPER, :TM73   # Thunder Wave (status)
  r :BLANKDISC, :METALHUNK, :PRISMSHARD, :TM74   # Gyro Ball (mid)
  r :BLANKDISC, :FURTUFT, :SILKTHREAD, :TM75   # Swords Dance (status)
  r :BLANKDISC, :ROCKCHUNK, :POLLEN, :TM76   # Stealth Rock (status)
  r :BLANKDISC, :FURTUFT, :ICECRYSTAL, :TM77   # Psych Up (status)
  r :BLANKDISC, :DARKSHARD, :GUNPOWDER, :TM78   # Snarl (low)
  r :BLANKDISC, :DARKSHARD, :PRISMSHARD, :TM79   # Dark Pulse (mid)
  r :BLANKDISC, :ROCKCHUNK, :ALLOYINGOT, :TM80   # Rock Slide (mid)
  r :BLANKDISC, :POLLEN, :PRISMSHARD, :TM81   # X-Scissor (mid)
  r :BLANKDISC, :FURTUFT, :PAPER, :PAPER, :TM82   # Sleep Talk (status)
  r :BLANKDISC, :SAND, :METALHUNK, :TM83   # Bulldoze (low)
  r :BLANKDISC, :PURPLEGOO, :PRISMSHARD, :TM84   # Poison Jab (mid)
  r :BLANKDISC, :MINDGEL, :FUSIONCORE, :TM85   # Dream Eater (high)
  r :BLANKDISC, :LEAF, :AMBERRESIN, :TM86   # Grass Knot (mid)
  r :BLANKDISC, :FURTUFT, :PAPER, :WAX, :TM87   # Swagger (status)
  r :BLANKDISC, :FEATHER, :ROCKCHUNK, :TM88   # Pluck (low)
  r :BLANKDISC, :POLLEN, :AMBERRESIN, :TM89   # U-turn (mid)
  r :BLANKDISC, :FURTUFT, :PAPER, :POLLEN, :TM90   # Substitute (status)
  r :BLANKDISC, :METALHUNK, :AMBERRESIN, :TM91   # Flash Cannon (mid)
  r :BLANKDISC, :MINDGEL, :SAND, :TM92   # Trick Room (status)
  r :BLANKDISC, :FURTUFT, :ROCKCHUNK, :TM93   # Cut (low)
  r :BLANKDISC, :FEATHER, :ALLOYINGOT, :TM94   # Fly (mid)
  r :BLANKDISC, :FISHSLIME, :PRISMSHARD, :TM95   # Surf (mid)
  r :BLANKDISC, :FURTUFT, :PRISMSHARD, :TM96   # Strength (mid)
  r :BLANKDISC, :FEATHER, :WAX, :TM97   # Defog (status)
  r :BLANKDISC, :MUSCLEFIBER, :ROCKCHUNK, :TM98   # Rock Smash (low)
  r :BLANKDISC, :FISHSLIME, :AMBERRESIN, :TM99   # Waterfall (mid)
  r :BLANKDISC, :FURTUFT, :AMBERRESIN, :TM100   # Rock Climb (mid)
  r :BLANKDISC, :FURTUFT, :SHINYDUST, :TM101   # Headbutt (mid)
  r :BLANKDISC, :FURTUFT, :PAPER, :LEAF, :TM102   # Sweet Scent (status)
  r :BLANKDISC, :ROCKCHUNK, :GUNPOWDER, :TM103   # Rollout (low)
  r :BLANKDISC, :GHOSTWRAP, :AMBERRESIN, :TM104   # Shadow Ball (mid)
  r :BLANKDISC, :FURTUFT, :GUNPOWDER, :TM105   # Hidden Power (low)
  r :BLANKDISC, :MUSCLEFIBER, :WAX, :TM106   # Detect (status)
  r :BLANKDISC, :MINDGEL, :MUSHROOMCAP, :TM107   # Rest (status)

  #-----------------------------------------------------------------------------
  # Fossils: each one from Ancient Shards + rock + a hint of what it was
  #-----------------------------------------------------------------------------
  { FISHSLIME: :HELIXFOSSIL,   SAND: :DOMEFOSSIL,       LEAF: :ROOTFOSSIL,
    SILKTHREAD: :CLAWFOSSIL,   BONEBIT: :SKULLFOSSIL,   METALHUNK: :ARMORFOSSIL,
    SCALES: :COVERFOSSIL,      FEATHER: :PLUMEFOSSIL,   DRAGONEMBER: :JAWFOSSIL,
    ICECRYSTAL: :SAILFOSSIL
  }.each { |g, fossil| r :ANCIENTSHARD, :ROCKCHUNK, g, fossil }
  # the Galar fossil halves: two Ancient Shards + what the half was
  { FEATHER: :FOSSILIZEDBIRD, FISHSLIME: :FOSSILIZEDFISH,
    DRAGONEMBER: :FOSSILIZEDDRAKE, ICECRYSTAL: :FOSSILIZEDDINO
  }.each { |g, fossil| r :ANCIENTSHARD, :ANCIENTSHARD, g, fossil }
  # four fossils pressed together: amber
  r "FOSSIL", "FOSSIL", "FOSSIL", "FOSSIL",          :OLDAMBER

  #-----------------------------------------------------------------------------
  # The Form Prism: the legendary goods, through a prism
  #-----------------------------------------------------------------------------
  r :MYSTICESSENCE, :STARCORE, :PRISMSHARD,          :FORMPRISM
  r :FUSIONCORE, :PRISMSHARD, :MINDGEL,              q(:FORMPRISM, 2)

  #=============================================================================
  # Built Pokémon: robots, machines, metal, goo and glued-together fossils
  # (only ones that don't evolve from something; never Mewtwo)
  #=============================================================================
  # junk and goo
  r :PURPLEGOO, :PURPLEGOO, :PURPLEGOO, :PURPLEGOO,  mon(:GRIMER, 10)
  r :SUPERTRASH, :PLASTICS, :PURPLEGOO,              mon(:TRUBBISH, 10)     # a trash bag come alive
  r :PURPLEGOO, :PURPLEGOO, :CHAOSGEL, :MINDGEL,     mon(:DITTO, 15)        # goo that copies
  # machines
  r :METALHUNK, :METALHUNK, :SPARKCOIL, :MINDGEL,    mon(:MAGNEMITE, 10)    # a magnet that thinks
  r :POKEBALL, :SPARKCOIL, :GUNPOWDER,               mon(:VOLTORB, 10)      # a ball that blows up
  r :BLANKDISC, :PLASTICS, :SPARKCOIL, :MINDGEL,     mon(:PORYGON, 15)      # a program
  r :SPARKCOIL, :GHOSTWRAP, :GHOSTWRAP, :PLASTICS,   mon(:ROTOM, 15)        # a ghost in an appliance
  r :ALLOYINGOT, :METALHUNK, :METALHUNK,             mon(:KLINK, 15)        # gears
  r :ALLOYINGOT, :GUNPOWDER, :PURPLEGOO,             mon(:VAROOM, 15)       # a poisoned engine
  r :FISHSLIME, :ICECRYSTAL, :GUNPOWDER, :FEATHER,   mon(:CASTFORM, 15)     # rain, snow, sun, sky
  # old clay, bronze and stone
  r :SAND, :SAND, :MINDGEL, :ANCIENTSHARD,           mon(:BALTOY, 15)       # a clay doll
  r :ROCKCHUNK, :SAND, :GHOSTWRAP, :ANCIENTSHARD,    mon(:GOLETT, 20)       # an ancient clay golem
  r :ALLOYINGOT, :MINDGEL, :ANCIENTSHARD,            mon(:BRONZOR, 20)      # an old bronze mirror
  r :ODDKEYSTONE, :GHOSTWRAP, :GHOSTWRAP, :DARKSHARD, mon(:SPIRITOMB, 25)   # 108 spirits in the keystone
  # Burmy: its cloak is what it's wrapped in
  r :SILKTHREAD, :SILKTHREAD, :LEAF,                 mon(:BURMY, 10, 0)     # Plant Cloak
  r :SILKTHREAD, :SILKTHREAD, :SAND,                 mon(:BURMY, 10, 1)     # Sandy Cloak
  r :SILKTHREAD, :SILKTHREAD, :TRASH,                mon(:BURMY, 10, 2)     # Trash Cloak
  # Galar fossils: two halves, each pair held together and woken its own way
  r :FOSSILIZEDBIRD, :FOSSILIZEDDRAKE, :AMBERRESIN, :SPARKCOIL,   mon(:DRACOZOLT, 10)  # glued with resin, jolted awake
  r :FOSSILIZEDBIRD, :FOSSILIZEDDINO,  :ICECRYSTAL, :THUNDERSTONE, mon(:ARCTOZOLT, 10)  # frozen together, struck by lightning
  r :FOSSILIZEDFISH, :FOSSILIZEDDRAKE, :PURPLEGOO, :POTION,       mon(:DRACOVISH, 10)  # stuck with goo, a Potion to wake it
  r :FOSSILIZEDFISH, :FOSSILIZEDDINO,  :FISHSLIME, :REVIVE,       mon(:ARCTOVISH, 10)  # sealed in slime, Revived
  # the advanced builds
  r :ALLOYINGOT, :MINDGEL, :STARCORE,                mon(:BELDUM, 20)       # metal from a meteor
  r :ALLOYINGOT, :ALLOYINGOT, :ANCIENTSHARD, :MYSTICESSENCE, mon(:REGISTEEL, 40)
  r :ALLOYINGOT, :VITALNECTAR, :MUSCLEFIBER, :CHAOSGEL,   mon(:TYPENULL, 40)    # a synthetic beast killer
  r :FUSIONCORE, :VITALNECTAR, :MUSCLEFIBER, :ALLOYINGOT, mon(:SILVALLY, 60)    # ... with its limiter off
  r :FUSIONCORE, :ALLOYINGOT, :ANCIENTSHARD, :SILKTHREAD,  mon(:GENESECT, 50)   # an ancient bug, rebuilt
  r :FUSIONCORE, :ALLOYINGOT, :MYSTICESSENCE, :PIXIEDUST,  mon(:MAGEARNA, 50)   # a heart made by hand
  # Future Paradox: a Fusion Core, an Alloy Ingot and its two types' goods
  { IRONTREADS:  %i[SAND METALHUNK],       IRONBUNDLE:  %i[ICECRYSTAL FISHSLIME],
    IRONHANDS:   %i[MUSCLEFIBER SPARKCOIL], IRONJUGULIS: %i[DARKSHARD FEATHER],
    IRONMOTH:    %i[GUNPOWDER PURPLEGOO],  IRONTHORNS:  %i[ROCKCHUNK SPARKCOIL],
    IRONVALIANT: %i[PIXIEDUST MUSCLEFIBER], IRONLEAVES:  %i[LEAF MINDGEL],
    IRONBOULDER: %i[ROCKCHUNK MINDGEL],    IRONCROWN:   %i[METALHUNK MINDGEL]
  }.each { |sp, (a, b)| r :FUSIONCORE, :ALLOYINGOT, a, b, mon(sp, 50) }
  # the two box legends: two Fusion Cores, a dragon's ember and what drives it
  r :FUSIONCORE, :FUSIONCORE, :DRAGONEMBER, :SPARKCOIL,   mon(:MIRAIDON, 72)  # the future: electric
  r :FUSIONCORE, :FUSIONCORE, :DRAGONEMBER, :MUSCLEFIBER, mon(:KORAIDON, 72)  # the past: muscle
end
