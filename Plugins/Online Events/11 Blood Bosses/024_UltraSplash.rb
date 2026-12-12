#===============================================================================
# Ultra Beasts: caught in the fighting (server: handlers/ultra_beasts.js _splash)
#
# Stand too close to a blow (a beast fight, or someone else's battle with one)
# while you aren't battling a beast yourself, and your team gets hurt:
#   ultra_splash { pct, by }  each Pokémon loses pct % of its max HP.
# Pokémon can faint from it; a whole team down whites you out.
#===============================================================================
module UltraSplash
  SPLASH_FLASH = Color.new(255, 70, 70, 170)
  @fainted  = []
  @whiteout = nil

  class << self
    def hit(d)
      return unless $player && $scene.is_a?(Scene_Map) && !$game_temp.in_battle
      pct = d["pct"].to_i.clamp(1, 100)
      alive = $player.party.select { |p| p && !p.egg? && p.hp > 0 }
      return if alive.empty?
      alive.each do |p|
        p.hp = [p.hp - [(p.totalhp * pct / 100.0).round, 1].max, 0].max
        @fainted << p.name if p.hp <= 0
      end
      $game_screen.start_flash(SPLASH_FLASH, 8)
      $game_screen.start_shake(4, 8, 8)
      pbSEPlay("Battle damage normal", 80) if FileTest.audio_exist?("Audio/SE/Battle damage normal")
      @whiteout = d["by"].to_s if $player.party.none? { |p| p && !p.egg? && p.hp > 0 }
    end

    # the messages wait until the player is free
    def tick
      return if @fainted.empty? && !@whiteout
      return unless $scene.is_a?(Scene_Map)
      return if $game_temp.in_battle || $game_temp.in_menu || $game_temp.message_window_showing ||
                pbMapInterpreterRunning? || $game_player.moving?
      names = @fainted.uniq
      @fainted = []
      if names.length == 1
        pbMessage(_INTL("{1} was caught in the fighting and fainted!", names[0]))
      elsif names.length > 1
        pbMessage(_INTL("{1} were caught in the fighting and fainted!", names.join(", ")))
      end
      return unless @whiteout
      by = @whiteout
      @whiteout = nil
      pbMessage(by.empty? ? _INTL("Your whole team was caught in the rampage...") :
                            _INTL("Your whole team was caught in {1}'s rampage...", by))
      pbStartOver
    rescue StandardError => e
      echoln("[UltraSplash] #{e.message}") if $DEBUG
    end
  end
end

NetworkClient.on("ultra_splash") { |d| UltraSplash.hit(d) }
EventHandlers.add(:on_frame_update, :ultra_splash, proc { UltraSplash.tick })
