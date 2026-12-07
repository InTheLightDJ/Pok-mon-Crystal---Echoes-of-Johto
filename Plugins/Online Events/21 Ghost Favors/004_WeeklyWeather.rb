#===============================================================================
# Weekly weather events (server: handlers/weekly_weather.js picks the week's)
#
# This week's maps get its weather (fog), and WEEKLY rate of the wild Pokémon
# there (in the grass and the overworld spawns) are one of its rare spawns
# (Gen 5+ Pokémon, by weight). The Pokégear radio's "Haunted Forecast" (6.5)
# tells everyone what's going on and where.
#===============================================================================
module WeeklyWeather
  @data  = nil      # the server's weekly_weather packet
  @hello = false
  @ours  = false    # we set the weather on this map (so we clear it when leaving)

  class << self
    attr_reader :data

    def set(d); @data = d if d.is_a?(Hash); refresh_weather; end
    def active?; @data && @data["active"]; end
    def maps; active? ? (@data["maps"] || []).map(&:to_i) : []; end
    def here?; $game_map && maps.include?($game_map.map_id); end

    def weather_sym
      w = (@data && @data["weather"]).to_s
      sym = w.empty? ? :Fog : w.to_sym
      GameData::Weather.exists?(sym) ? sym : :Fog
    rescue StandardError
      :Fog
    end

    def refresh_weather
      return unless $game_screen && $game_map
      # (@ours: the weather we set, so a wish's new weather replaces it and
      # leaving clears it)
      if here?
        if $game_screen.weather_type == :None || (@ours && $game_screen.weather_type == @ours && @ours != weather_sym)
          $game_screen.weather(weather_sym, 6, 0)
          @ours = weather_sym
        end
      elsif @ours
        $game_screen.weather(:None, 0, 0) if $game_screen.weather_type == @ours
        @ours = false
      end
    end

    # a wild Pokémon just picked on one of this week's maps: maybe a rare one
    def swap(enc)
      return unless active? && here? && enc.is_a?(Array) && enc[0]
      return unless rand < (@data["rate"] || 0.12).to_f
      list = (@data["spawns"] || []).select { |s| GameData::Species.exists?(s[0].to_s.to_sym) }
      return if list.empty?
      total = list.sum { |s| [s[1].to_i, 1].max }
      r = rand(total)
      pick = list.find { |s| (r -= [s[1].to_i, 1].max) < 0 } || list[0]
      enc[0] = pick[0].to_s.to_sym
    end

    def radio_lines
      return [_INTL("...kssshhh..."), _INTL("(Only static. Connect to the server to hear the forecast.)")] unless @data
      (@data["radio"] || []).map(&:to_s)
    end

    def tick
      now = defined?(NetworkAuth) && NetworkAuth.logged_in? && $player
      NetworkClient.send_msg({ action: "weekly_weather_hello" }) if now && !@hello
      @hello = now
    end
  end
end

NetworkClient.on("weekly_weather") { |d| WeeklyWeather.set(d) }
EventHandlers.add(:on_frame_update, :weekly_weather, proc { WeeklyWeather.tick })
EventHandlers.add(:on_enter_map, :weekly_weather, proc { |_old| WeeklyWeather.refresh_weather })
EventHandlers.add(:on_wild_species_chosen, :weekly_weather, proc { |enc| WeeklyWeather.swap(enc) })

#-------------------------------------------------------------------------------
# The Haunted Forecast (Pokégear radio 6.5)
#-------------------------------------------------------------------------------
RadioHandlers.add(:radio_show, :haunted_forecast, {
  "name"      => _INTL("Haunted Forecast"),
  "channel"   => 6.5,
  "bgm"       => "GSC 085 Lavender Town",
  "condition" => proc { true },
  "show"      => proc { |window|
    intro = [_INTL("DJ Wisp : THE HAUNTED FORECAST!")]
    next pbGetRadioFormatLine(window, WeeklyWeather.radio_lines, intro)
  }
})
