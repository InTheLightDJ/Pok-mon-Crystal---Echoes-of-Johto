#===============================================================================
# The Ghost Guy's fixes (server: handlers/ghost_helper.js, ghost_trainer.js)
#
# Players tell him in chat what's broken ("the doors in Goldenrod are broken",
# "no NPCs on Route 42", "the Game Corner machines are broken"); he walks
# there, stands on each broken thing a while, and fixes it. The server takes
# it off the boss's broken list (Blood Deoxys / Mewtwo / Celebi / Suicune)
# and tells every game (ghost_helper_fix { map_id, ids }): an event fixed on a
# map that's loaded comes back now, fading in with a happy bubble. Anywhere
# else it's simply there next time the map loads.
#===============================================================================
GHOST_HELPER_FADE_TIME = 0.8          # seconds a fixed event takes to fade in
GHOST_HELPER_FIX_SE    = "Use item in party"

module GhostHelper
  @fading = {}     # [map_id, event_id] => when it started

  class << self
    def fix(d)
      map_id = d["map_id"].to_i
      ids = (d["ids"] || []).map(&:to_i)
      return if ids.empty? || !$scene.is_a?(Scene_Map)
      map = BloodMewtwo.loaded_maps.find { |m| m.map_id == map_id } rescue nil
      return unless map
      now = System.unscaled_uptime
      ids.each do |eid|
        ev = map.events[eid]
        next if !ev || !ev.instance_variable_get(:@erased)
        next if $PokemonMap&.erasedEvents&.[]([map_id, eid])      # erased by the game itself: stays gone
        ev.instance_variable_set(:@erased, false)
        ev.refresh
        ev.opacity = 0
        @fading[[map_id, eid]] = now
        ev.animation_id = happy_anim_id
      end
      play_se if map == $game_map
    end

    def happy_anim_id
      @happy_anim_id ||= begin
        anims = load_data("Data/Animations.rxdata")
        anims.index { |a| a && a.name == "Happy" } || 9
      rescue StandardError
        9
      end
    end

    def play_se
      pbSEPlay(GHOST_HELPER_FIX_SE) if FileTest.audio_exist?("Audio/SE/#{GHOST_HELPER_FIX_SE}")
    rescue StandardError
      nil
    end

    def tick
      return if @fading.empty?
      now = System.unscaled_uptime
      @fading.delete_if do |(map_id, eid), start|
        map = (BloodMewtwo.loaded_maps.find { |m| m.map_id == map_id } rescue nil)
        ev = map&.events&.[](eid)
        next true unless ev
        t = ((now - start) / GHOST_HELPER_FADE_TIME).clamp(0, 1)
        ev.opacity = (255 * t).to_i
        t >= 1
      end
    end
  end
end

NetworkClient.on("ghost_helper_fix") { |d| GhostHelper.fix(d) }
EventHandlers.add(:on_frame_update, :ghost_helper, proc { GhostHelper.tick })
