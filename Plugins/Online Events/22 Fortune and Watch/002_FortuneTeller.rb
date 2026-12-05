#===============================================================================
# The fortune teller (server: handlers/fortune.js)
#
# An NPC event with a Script command:  pbFortuneTeller
#   (or pbFortuneTeller("Madame Vera") for a name in the messages)
#
# 1 server token (Stardust first), once a day (the server's day: asking again
# just retells today's). For a day after, the wild Pokémon the game makes
# (grass, caves, water, the ones walking around) are touched by it:
#   levels  good: +1-3 levels (up to 100, even past the area's cap)   bad: -1-3
#   ivs     good: each IV under 30 gets 1-2 extra rolls, keeps the best
#           bad:  each IV of 30+ gets 1-2 extra rolls, keeps the worst
#   shiny   good: shiny odds doubled                                  bad: halved
#   catch   good: catch rate doubled                                  bad: halved
#   crit    good: your Pokémon's critical hits about x2               bad: about x0.5
# and the server's own (nothing to do here but the words):
#   tokens  good: event/prize Server Tokens x2 until you log off      bad: halved
#   blood   (very rare) good: a blood boss you can see wakes          bad: one that's out leaves
#   bloodmoon (half as likely): red nights and Blood Ursaluna until midnight (003_BloodMoon.rb)
# She only hints at which.
#===============================================================================
class PokemonGlobalMetadata
  attr_accessor :fortune     # { "kind", "good", "n", "until" (Time#to_i) } or nil
end

module Fortune
  # _INTL: HINTS
  HINTS = {
    ["levels", true] => [
      "I see... strong Pokémon in your future. Tougher than the land should allow.",
      "The grass grows taller where you walk... and so do the Pokémon in it.",
      "Mighty creatures stir ahead of you. They have trained while you slept."
    ],
    ["levels", false] => [
      "I see... small, weary Pokémon on your path. They seem younger somehow.",
      "The wild ones shrink from you today. Smaller... weaker... sleepier.",
      "Your path is full of little ones. Barely out of the egg, it seems."
    ],
    ["ivs", true] => [
      "I see... Pokémon born under a lucky star. Their hidden gifts shine brighter.",
      "The spirits polish the wild ones for you. What lies within them gleams.",
      "Something deep inside the Pokémon you meet... is better than it ought to be."
    ],
    ["ivs", false] => [
      "I see... the wild ones' finest gifts dulled. Their best is not quite their best.",
      "Something within the Pokémon you meet has lost its shine. A pity.",
      "The stars tarnish what was perfect. Even the gifted ones fall a little short."
    ],
    ["shiny", true] => [
      "I see... a glimmer. Colors that shouldn't be. They find you more easily now.",
      "Sparkles follow your footsteps. Keep your eyes open, child.",
      "The rare light dances closer to you today."
    ],
    ["shiny", false] => [
      "I see... the colors fading. The rare glimmer hides from you.",
      "The sparkle turns its face away. It will be shy around you.",
      "Dull skies ahead. What shines will shine less often for you."
    ],
    ["catch", true] => [
      "I see... Poké Balls that hold tight. The wild ones won't struggle so.",
      "Your throws are blessed. What you aim for, you keep.",
      "The wild Pokémon feel... drawn to you. Willing, even."
    ],
    ["catch", false] => [
      "I see... Poké Balls that tremble and burst. The wild ones fight to stay free.",
      "Slippery days ahead. What you aim for will wriggle away.",
      "The wild ones are restless around you. They won't go quietly."
    ],
    ["crit", true] => [
      "I see... your Pokémon striking true. Right where it hurts the most.",
      "Their aim is sharp today. Every weak spot shows itself to them.",
      "The spirits guide your Pokémon's blows... to the places that matter."
    ],
    ["crit", false] => [
      "I see... blows that glance away. Your Pokémon can't find the soft spots.",
      "Their aim wavers today. Close... but never quite where it counts.",
      "The weak points hide from your Pokémon. Even lucky blows go astray."
    ],
    ["tokens", true] => [
      "I see... coins. Lots of coins. Win something while you're here, and the spirits pay twice.",
      "Fortune favors you... for as long as you stay. Don't leave too soon.",
      "Every prize you earn today glitters a little brighter. Stay a while."
    ],
    ["tokens", false] => [
      "I see... a hole in your pocket. Prizes slip through it until you go home.",
      "The spirits take their cut today. Rest, and it ends.",
      "Whatever you win... half of it fades away. At least until you leave."
    ],
    ["blood", true] => [
      "I see... red eyes in the dark. Something old has woken. And it knows your name.",
      "The crystal... it's bleeding. Something terrible stirs, and it's coming your way.",
      "No... no, this is too strong. A beast of blood walks again. Be ready, child."
    ],
    ["blood", false] => [
      "I see... a hunter of blood, slipping back into its sleep. The world breathes again.",
      "Something terrible was loose... and now it's gone. Was that your doing?",
      "The red in the crystal fades away. One of them has gone quiet."
    ],
    ["bloodmoon", true] => [
      "I see... a red moon. Tonight it rises for you, and something big and hungry walks beneath it.",
      "The moon will bleed tonight, child. Stay out of the tall grass... unless you bring a bear of your own.",
      "A blood moon, I see... and under it, a beast that only its own kind can bring down."
    ]
  }
  HINTS[["bloodmoon", false]] = HINTS[["bloodmoon", true]]

  class << self
    def active
      f = $PokemonGlobal&.fortune
      return nil unless f.is_a?(Hash) && f["until"].to_i > Time.now.to_i
      f
    end

    def hint(f)
      list = HINTS[[f["kind"].to_s, f["good"] == true]] || ["The mists are thick... I see only change."]
      _INTL(list[f["v"].to_i % list.length])
    end

    def boss?(pkmn)
      pkmn.species.to_s =~ /\A(BLOOD|SHADOW|BLACKTOSE)/
    end

    def apply(pkmn)
      f = active or return
      return if boss?(pkmn)
      n = [f["n"].to_i, 1].max
      good = f["good"] == true
      case f["kind"]
      when "levels"
        lv = (pkmn.level + (good ? n : -n)).clamp(1, 100)
        return if lv == pkmn.level
        pkmn.level = lv
        pkmn.calc_stats
      when "ivs"
        data = pkmn.species_data
        legend = data.has_flag?("Legendary") || data.has_flag?("Mythical") || data.has_flag?("UltraBeast")
        GameData::Stat.each_main do |s|
          v = pkmn.iv[s.id]
          if good && v < 30
            n.times { v = [v, rand(Pokemon::IV_STAT_LIMIT + 1)].max }
          elsif !good && v >= 30 && !legend
            v = Array.new(n) { rand(Pokemon::IV_STAT_LIMIT + 1) }.min
          end
          pkmn.iv[s.id] = v
        end
        pkmn.calc_stats
      when "shiny"
        if good
          pkmn.shiny = true if !pkmn.shiny? && rand(65_536) < Settings::SHINY_POKEMON_CHANCE
        elsif pkmn.shiny? && rand(2) == 0
          pkmn.shiny = false
        end
      end
    rescue StandardError => e
      echoln("[Fortune] #{e.message}") if $DEBUG
    end

    def catch_mult
      f = active
      return 1 unless f && f["kind"] == "catch"
      f["good"] == true ? 2.0 : 0.5
    end

    def adjust_catch_rate(pkmn, catch_rate)
      m = catch_mult
      return catch_rate if m == 1
      [((catch_rate || pkmn.species_data.catch_rate) * m).round, 1].max
    end

    # :good / :bad while a crit fortune is on, else nil
    def crit_luck
      f = active
      return nil unless f && f["kind"] == "crit"
      f["good"] == true ? :good : :bad
    end
  end
end

# the crit fortune: the player's own Pokémon (not in online battles, whose
# rolls both games have to share)
module FortuneCrit
  def pbIsCritical?(user, target)
    crit = super
    luck = (Fortune.crit_luck rescue nil)
    return crit if !luck || !user&.pbOwnedByPlayer?
    return crit if defined?(Battle::NetworkPvP) && @battle.is_a?(Battle::NetworkPvP)
    return crit if defined?(Battle::Coop) && @battle.is_a?(Battle::Coop)
    if luck == :good
      crit || super                  # a second chance: about twice as often
    else
      crit && (super || rand(2) == 0)   # about half as often (sure hits stay sure)
    end
  end
end
Battle::Move.prepend(FortuneCrit)

# runs after the game's own wild Pokémon changes (this plugin loads late)
EventHandlers.add(:on_wild_pokemon_created, :fortune, proc { |pkmn| Fortune.apply(pkmn) })

module FortuneCatch
  def pbCaptureCalc(pkmn, battler, catch_rate, ball)
    super(pkmn, battler, Fortune.adjust_catch_rate(pkmn, catch_rate), ball)
  end
end
Battle.prepend(FortuneCatch)
# co-op battles have their own capture math: the same touch
module FortuneCatchCoop
  def pbCaptureCalc(pkmn, battler, catch_rate, ball)
    super(pkmn, battler, Fortune.adjust_catch_rate(pkmn, catch_rate), ball)
  end
end
Battle::Coop.prepend(FortuneCatchCoop) if defined?(Battle::Coop)

def pbFortuneTeller(name = nil)
  me = name ? "#{name}: " : ""
  unless (NetworkClient.connected? rescue false) && (NetworkAuth.logged_in? rescue false)
    pbMessage(_INTL("{1}The spirits are quiet... they only speak when you're online.", me))
    return false
  end
  pbMessage(_INTL("{1}Ahh, a seeker. Cross my palm with a single token, and I shall read your fortune.", me))
  unless pbConfirmMessage(_INTL("{1}One token... once a day. Shall I look?", me))
    pbMessage(_INTL("{1}The future will wait for you. It always does.", me))
    return false
  end
  r = FortuneNet.ask("fortune_buy")
  if !r
    pbMessage(_INTL("{1}The mists are too thick right now... come back in a moment.", me))
    return false
  elsif r["event"] == "fortune_no"
    pbMessage(_INTL("{1}{2}", me, r["reason"].to_s))
    return false
  end
  f = { "kind" => r["kind"].to_s, "good" => r["good"] == true, "n" => r["n"].to_i,
        "until" => Time.now.to_i + (r["ms"].to_i / 1000), "v" => rand(3) }
  # the Blood Moon: the rest of the real day (003_BloodMoon.rb)
  f["until"] = BloodMoon.midnight if f["kind"] == "bloodmoon" && defined?(BloodMoon)
  if r["again"]
    old = $PokemonGlobal.fortune
    f["v"] = old["v"] if old.is_a?(Hash) && old["kind"] == f["kind"]   # the same words as this morning
    $PokemonGlobal.fortune = f if r["ms"].to_i > 0
    pbMessage(_INTL("{1}I have already read your fortune today, child. The spirits do not repeat themselves...", me))
    pbMessage(_INTL("{1}...but I remember what they said: \"{2}\"", me, Fortune.hint(f)))
    pbMessage(_INTL("{1}...though you went away, and took that luck with you.", me)) if r["gone"]
    pbMessage(_INTL("{1}Come back tomorrow.", me))
    return true
  end
  $PokemonGlobal.fortune = f
  pbSEPlay("Mining reveal") if FileTest.audio_exist?("Audio/SE/Mining reveal")
  old_tone = $game_screen ? $game_screen.tone.clone : nil
  $game_screen.start_tone_change(Tone.new(-60, -40, 20, 40), 20) if old_tone
  pbMessage(_INTL("{1}Mmmm... the crystal clouds over...", me))
  pbMessage(_INTL("{1}{2}", me, Fortune.hint(f)))
  $game_screen.start_tone_change(old_tone, 20) if old_tone
  last = if f["kind"] == "bloodmoon"
           _INTL("...Every night until the day is done. Bring an Ursaring, child. Nothing else will do.")
         elsif f["kind"] == "blood"
           f["good"] ? _INTL("...Whether that's luck or a curse, I can't say. Be careful out there.") :
                       _INTL("...Some would call that a blessing. Others would be very disappointed.")
         elsif f["good"]
           _INTL("The spirits smile on you. Until tomorrow, child.")
         else
           _INTL("...I'm sorry. The spirits are not kind to everyone. It will pass by tomorrow.")
         end
  pbMessage(_INTL("{1}{2}", me, last))
  true
end
