#===============================================================================
# Ghost station (Pokégear radio 3.5; server: handlers/ghost_radio.js)
#
# One dial spot, three shows, picked by the game's clock:
#   Day (6:00-19:59)   "Ghost Hunters": Rusty reads live ghost sightings from
#                      the server (the Ghost Guy/Girl's route, their dates,
#                      Minigame Jack the traitor) plus a hunting tip.
#   Night              "Night Callers": Mona takes call-ins. Callers who saw
#                      the creepypasta that's out now (server) come first, then
#                      a few stories from CALLS (works offline too).
#   Friday 1:00-1:29   Dead air. Garbled voices on a station with no name.
#===============================================================================
module GhostRadio
  REFRESH   = 15
  DEAD_WDAY = 5            # Friday
  DEAD_HOUR = 1            # 1:00 ...
  DEAD_MINS = 30           # ... to 1:29
  STORIES_PER_LOOP = 3
  BGM = {
    :day   => "GSC 023 Sprout Tower",
    :night => "GSC 085 Lavender Town",
    :dead  => "GSC 029 Voices of the Unown",
  }

  TIPS = [
    "Hunting tip: never insult a ghost. They remember. And they hold grudges.",
    "Hunting tip: if a ghost is mad at you, say sorry. It can't hurt. Probably.",
    "Hunting tip: if a ghost asks you to play tag, start running BEFORE they count.",
    "Hunting tip: if your Pokégear goes cold in your hand, a ghost is close.",
    "Hunting tip: bring two cameras. In case the first one gets possessed.",
    "Hunting tip: ghosts love the Game Corner. They never pay for anything.",
    "Hunting tip: ghosts can walk through walls. You can't. Plan your route.",
    "Hunting tip: a ghost that won't stop following you just wants a friend. Or your soul.",
    "Hunting tip: ghosts get lonely too. Say hi in chat sometime.",
    "Hunting tip: the Burned Tower is NOT a date spot. Unless you're dead.",
  ]

  # Night call-ins: each one plays as a little block of lines.
  CALLS = [
    ["Caller from Lavender Town: Every night at 3 AM, the old radio tower plays a lullaby.",
     "Caller: The thing is... the tower has been unplugged for years.",
     "Mona : Turn your radio off at 2:59, hon."],
    ["Caller from Goldenrod City: I opened my PC and Box 14 was full.",
     "Caller: I never used Box 14. Every Pokémon in it was nicknamed HELP."],
    ["Caller from Ecruteak City: I walked past the Burned Tower and smelled smoke.",
     "Caller: A girl's voice asked me if I'd seen her Eevee. When I turned around, nobody was there.",
     "Mona : ...Some fires never really go out."],
    ["Caller from Route 39: A Gengar was grinning at me from behind a fence.",
     "Caller: It said, \"I dare you.\" I didn't stay to hear the rest.",
     "Mona : Good. Never take a dare from a Gengar. Ask around about why."],
    ["Caller from New Bark Town: My Pokégear rang last night.",
     "Caller: The caller ID was my own number. I picked up and heard myself breathing."],
    ["Caller from Azalea Town: The Slowpoke in the well keep losing their tails.",
     "Caller: That's normal. But last night I heard something chewing down there. Slowly."],
    ["Caller from Route 36: That weird tree that blocks the road moved last night.",
     "Caller: There were footprints all around my tent this morning. Little wooden ones."],
    ["Caller from Cherrygrove City: Have you ever noticed every Pokémon Center nurse has the same face?",
     "Caller: I asked one where she was born. She said, \"Here.\" Then she smiled for a really long time."],
    ["Caller from Olivine City: I traded for a Pokémon online. Its trainer was named YOU.",
     "Caller: ID number 00000. It stares at me when I sleep."],
    ["Caller from Dark Cave: I used Flash in the dark part of the cave.",
     "Caller: I counted the eyes. There were a lot more eyes than Zubat."],
    ["Caller from the Ice Path: There were footprints in the snow in front of me.",
     "Caller: My size. My shoes. Going the same way I was. Fresh."],
    ["Caller from the Ruins of Alph: The Unown on the wall spelled out my name.",
     "Caller: Then they spelled BEHIND.",
     "Mona : Did you look? ...Don't tell me. I don't want to know."],
    ["Caller from Violet City: I loaded my game and there was a third save file.",
     "Caller: Its trainer name was my name. Its play time was 999:59. I never played that much."],
    ["Caller from Route 34: There's a Hypno that hums outside the Day-Care at night.",
     "Caller: The Pokémon in the Day-Care all hum the same tune now."],
    ["Caller from Goldenrod City: The bike shop's display bike pedals by itself after closing.",
     "Caller: I watched it through the window for an hour. It never got anywhere. It never stopped."],
    ["Caller from the Lake of Rage: I was surfing and looked down into the water.",
     "Caller: Two big red eyes looked back up at me. They followed me all the way to shore."],
    ["Caller from Sprout Tower: After the monks go to bed, the middle pillar keeps swaying.",
     "Caller: And somebody up on the top floor counts. Out loud. They got to 99 and stopped."],
    ["Caller from Mt. Moon: The Clefairy were dancing in a circle again.",
     "Caller: A hiker was asleep in the middle. They say he's been asleep there since last year."],
    ["Caller from Mt. Silver: I found an old game cartridge in the snow. The label just said \"...\"",
     "Caller: The world inside was empty. Just one trainer standing at the top, waiting for me."],
    ["Caller from Blackthorn City: My Pokédex entry for Haunter changed by itself.",
     "Caller: Now it says: IT KNOWS YOU ARE READING THIS."],
    ["Caller from Goldenrod City: I got a haircut in the Underground.",
     "Caller: My Pokémon loves my new look. But my reflection still has the old one."],
    ["Caller from the Goldenrod Dept. Store: At midnight the elevator has a button for B13.",
     "Caller: I pressed it. The doors opened on a floor full of shoppers, all facing the wall.",
     "Mona : Did you get anything nice? ...No? Smart."],
    ["Caller from Route 29: A flock of Pidgey flew over me in a weird shape.",
     "Caller: It took me a minute to see it. They were spelling GO HOME."],
    ["Caller from Route 34: The Day-Care man waved me over to say he had an Egg for me.",
     "Caller: I've never left a Pokémon there. Not once. He says it hatched already. It's waiting."],
    ["Caller: Joey called to tell me about his top percentage Rattata.",
     "Caller: Joey's Rattata passed away years ago. He still calls every night."],
    ["Caller from the Whirl Islands: There's singing under the water at the bottom of the islands.",
     "Caller: It isn't Lugia. Lugia doesn't know the words."],
    ["Caller from Cianwood City: Every bottle of medicine in the pharmacy was empty this morning.",
     "Caller: The seals were still on them. Something drank right through the glass."],
    ["Caller from the National Park: I went to the park at night when the contest was closed.",
     "Caller: I could hear the judge out in the grass, counting points for a bug nobody caught."],
    ["Caller from Vermilion City: I heard the S.S. Anne's horn from the dock tonight.",
     "Caller: The S.S. Anne left years ago. Nobody ever saw it come back."],
    ["Caller from Route 12: The Poké Flute played on its own where the Snorlax used to sleep.",
     "Caller: Something big woke up. I heard it yawn. I didn't stick around."],
    ["Caller from Pallet Town: There's a lab coat hanging in the professor's window every night.",
     "Caller: It waves. There's nobody in it."],
    ["Caller from Cerulean City: The cave north of town is sealed off now.",
     "Caller: But if you put your ear to the rocks you can hear something talking back."],
    ["Caller from Saffron City: The Fighting Dojo's dummy had a bruise on it this morning.",
     "Caller: It wasn't there when they closed. Training dummies don't bruise."],
    ["Caller from Fuchsia City: I swear one of the Safari Zone Pokémon followed me home.",
     "Caller: I left it in the Safari Zone. It keeps leaving footprints on my doormat."],
    ["Caller: ...Hi, Mona. Love the show. I'm listening right now, actually.",
     "Caller: And I can hear MY OWN voice coming out of my radio. A second late.",
     "Mona : ...Hon, this call is coming from inside your Pokégear."],
  ]

  # Dead air (Friday 1:00-1:29): whispers through the static
  WHISPERS = [
    "...a Gengar... and a dare... he should have said no...",
    "...the tower is burning... where is my Eevee... why is it crying...",
    "...is anyone there... it is past one... you should be asleep...",
    "...we can see your light is on...",
    "...count the ghosts... one more than yesterday...",
    "...turn the dial... no... don't...",
    "...this station does not exist... this station does not exist...",
    "...{1}... {1}... we know your name...",
    "...the dead don't sleep... they wait...",
    "...one fell for a dare... one fell in a fire... who falls next...",
    "...tell no one you heard this...",
    "...see you next week, {1}...",
  ]
  NOISE = "#@%&*?~_"

  @day    = nil
  @night  = []
  @asked  = nil

  class << self
    def online?
      defined?(NetworkAuth) && NetworkAuth.logged_in? && defined?(NetworkClient)
    end

    def set(d)
      return if !d.is_a?(Hash)
      @day   = (d["day"] || []).map(&:to_s)
      @night = (d["night"] || []).map(&:to_s)
    end

    def ask
      return if !online?
      now = System.uptime
      return if @asked && now - @asked < REFRESH
      @asked = now
      NetworkClient.send_msg({ action: "ghost_radio_req" })
    end

    def show
      t = pbGetTimeNow
      return :dead if t.wday == DEAD_WDAY && t.hour == DEAD_HOUR && t.min < DEAD_MINS
      return :night if t.hour >= 20 || t.hour < 6
      return :day
    end

    def name
      case show
      when :dead  then "???"
      when :night then _INTL("Night Callers")
      else             _INTL("Ghost Hunters")
      end
    end

    def bgm
      BGM[show]
    end

    def garble(str)
      str.chars.map { |c| (c =~ /[a-z]/i && rand(100) < 22) ? NOISE[rand(NOISE.length)] : c }.join
    end

    def day_lines
      ask
      return [_INTL("Rusty : Our EMF meter needs a signal. Connect to the server and we'll go hunting!")] if !online?
      return [_INTL("Rusty : Hold on, folks... the meter is warming up...")] if !@day
      return @day.map { |l| "Rusty : " + l } + ["Rusty : " + TIPS.sample]
    end

    def night_lines
      ask
      out = @night.dup
      CALLS.sample(STORIES_PER_LOOP).each { |c| out.concat(c) }
      out << ["Mona : The lines are still open. If you dare.",
              "Mona : Keep those calls coming. And keep a light on.",
              "Mona : Sweet dreams, everybody. Try to have some."].sample
      return out
    end

    def dead_lines
      nm = $player ? $player.name : "trainer"
      out = ["...kkhhhhsssssshhhhh..."]
      WHISPERS.sample(4).each do |w|
        out << garble(_INTL(w, nm))
        out << ["...shhhhhh...", "...kssshhh...", "......", "...click..."].sample
      end
      return out
    end

    def lines(window)
      case show
      when :dead
        return pbGetRadioFormatLine(window, dead_lines, ["...?"])
      when :night
        return pbGetRadioFormatLine(window, night_lines,
                                    [_INTL("Mona : NIGHT CALLERS. The lines are open. Lock your doors.")])
      else
        return pbGetRadioFormatLine(window, day_lines,
                                    [_INTL("Rusty : GHOST HUNTERS LIVE! We hunt them so you don't have to!")])
      end
    end
  end
end

NetworkClient.on("ghost_radio") { |d| GhostRadio.set(d) }

RadioHandlers.add(:radio_show, :ghost_station, {
  "name"      => proc { GhostRadio.name },
  "channel"   => 3.5,
  "bgm"       => proc { GhostRadio.bgm },
  "condition" => proc { true },
  "show"      => proc { |window| next GhostRadio.lines(window) }
})
