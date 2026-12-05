#===============================================================================
# Watch safety
#   JackWatch, the Ghost Guy watch and being carried (Ghost Guy, Blood
#   Cresselia, Blood Darkrai) hide the player and switch the Start menu off
#   while they last. Those are saved with the game ($game_system /
#   $game_player), so an autosave in the middle (they change maps) followed by
#   a crash or a quit left a save with no menu and an invisible player.
#   - no autosaves while one of them is going on
#   - the first moment on the map after loading: none of them can be going on
#     yet, so a menu that's still off (and a hidden player) is put back
#===============================================================================
module WatchSafety
  WATCHERS = [:MinigameJackWatch, :GhostTrainer, :GhostGirl, :BloodCresselia, :BloodDarkrai]

  def self.busy?
    WATCHERS.any? do |m|
      next false unless Object.const_defined?(m)
      mod = Object.const_get(m)
      mod.respond_to?(:watching?) && mod.watching?
    end
  rescue StandardError
    false
  end

  def self.repair
    return if $game_temp.instance_variable_get(:@watch_safety_done)
    return unless $scene.is_a?(Scene_Map) && $game_system && $game_player
    $game_temp.instance_variable_set(:@watch_safety_done, true)
    return if busy?
    if $game_system.menu_disabled
      $game_system.menu_disabled = false
      echoln("[WatchSafety] the Start menu was left off in this save: switched back on")
    end
    $game_player.transparent = false if $game_player.transparent
  end
end

alias _watch_safety_pbCanAutosave? pbCanAutosave?
def pbCanAutosave?
  return false if WatchSafety.busy?
  _watch_safety_pbCanAutosave?
end

EventHandlers.add(:on_frame_update, :watch_safety, proc { WatchSafety.repair })
