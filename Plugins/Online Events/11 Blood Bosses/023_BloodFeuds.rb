#===============================================================================
# Blood bosses having a go at each other on your map (server: blood_feuds.js):
# the ground shakes. An Ultra Beast pounding on one shakes it harder.
#   blood_feud_hit { map_id, by, target, ultra }
#===============================================================================
module BloodFeuds
  def self.hit(d)
    return unless $scene.is_a?(Scene_Map) && $game_map&.map_id == d["map_id"].to_i
    if d["ultra"]
      $game_screen.start_shake(7, 8, 16)
      se("Anim/Earth4", 70)
    else
      $game_screen.start_shake(4, 9, 10)
      $game_screen.start_flash(Color.new(160, 0, 0, 90), 6)
      se("Anim/Slash", 60)
    end
  rescue StandardError => e
    echoln("[BloodFeuds] #{e.message}")
  end

  def self.se(name, vol)
    pbSEPlay(name, vol) if FileTest.audio_exist?("Audio/SE/#{name}")
  end
end

NetworkClient.on("blood_feud_hit") { |d| BloodFeuds.hit(d) }
