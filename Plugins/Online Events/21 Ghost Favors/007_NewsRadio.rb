#===============================================================================
# Phenomena Watch (Pokégear radio 9.5; server: handlers/news_radio.js)
#
# News of what's out there right now, top story first: Ultra Beasts loose (the
# quakes, where they are, towns in rubble), else the blood bosses this player
# can see, else world bosses, Shadow Lugia, creepypastas, mini bosses and
# mythical sightings. The station asks the server each time its bulletin
# starts over (at most every REFRESH seconds) and plays the last answer.
#===============================================================================
module NewsRadio
  REFRESH = 15
  BGM = {
    "ultra"  => "GSC 071 Team Rocket HQ",
    "blood"  => "GSC 061 Burned Tower",
    "normal" => "GSC 108 Pokégear Radio - Pokémon Channel",
    "quiet"  => "GSC 108 Pokégear Radio - Pokémon Channel",
  }
  @lines  = nil
  @tier   = "quiet"
  @asked  = nil

  class << self
    attr_reader :tier

    def online?
      defined?(NetworkAuth) && NetworkAuth.logged_in? && defined?(NetworkClient)
    end

    def set(d)
      return if !d.is_a?(Hash)
      @tier  = d["tier"].to_s
      @lines = (d["lines"] || []).map(&:to_s)
    end

    def ask
      return if !online?
      now = System.uptime
      return if @asked && now - @asked < REFRESH
      @asked = now
      NetworkClient.send_msg({ action: "news_radio_req" })
    end

    def lines
      ask
      return [_INTL("...only static. Connect to the server to hear the news.")] if !online?
      return [_INTL("Tuning in... stay on the line for the latest reports.")] if !@lines || @lines.empty?
      return @lines
    end

    def bgm
      BGM[@tier] || BGM["quiet"]
    end
  end
end

NetworkClient.on("news_radio") { |d| NewsRadio.set(d) }

RadioHandlers.add(:radio_show, :phenomena_watch, {
  "name"      => _INTL("Phenomena Watch"),
  "channel"   => 9.5,
  "bgm"       => proc { NewsRadio.bgm },
  "condition" => proc { true },
  "show"      => proc { |window|
    intro = [_INTL("DJ Quake : PHENOMENA WATCH!")]
    next pbGetRadioFormatLine(window, NewsRadio.lines, intro)
  }
})
