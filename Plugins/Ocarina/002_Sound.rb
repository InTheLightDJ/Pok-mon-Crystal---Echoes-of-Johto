#===============================================================================
# Ocarina - the sound. One note at a time on the BGS channel (the map's BGS
# is put back when the ocarina closes). Each Audio/BGS/Ocarina/oc_<note>.ogg
# is a short breathy attack, then a 2 second seamless loop (LOOPSTART /
# LOOPLENGTH tags), so a note lasts as long as it's held. A finger change
# while blowing starts the new note after its attack (legato, like a real
# ocarina: no new "tu").
#===============================================================================
module Ocarina
  module Sound
    DIR     = "Audio/BGS/Ocarina/"
    ATTACK  = 0.06     # seconds: where each file's loop starts
    RELEASE = 45       # ms fade when a note ends

    @note = nil

    class << self
      attr_reader :note

      def playing? = !@note.nil?

      def volume
        se = ($PokemonSystem.sevolume rescue 100) || 100
        (Ocarina.settings[:volume] * se / 100.0).round.clamp(0, 100)
      end

      # i: note index (Ocarina::NOTE_NAMES); legato: no attack
      def play(i, legato = false)
        file = DIR + "oc_" + NOTE_FILES[i]
        Audio.bgs_stop unless legato && @note && @note != i
        begin
          Audio.bgs_play(file, volume, 100, legato ? ATTACK : 0)
        rescue ArgumentError
          Audio.bgs_play(file, volume, 100)
        end
        @note = i
      rescue StandardError => e
        echoln("[Ocarina] #{e.message}") if $DEBUG
        @note = nil
      end

      def stop(fade = true)
        return unless @note
        @note = nil
        fade ? Audio.bgs_fade(RELEASE) : Audio.bgs_stop
      rescue StandardError
        Audio.bgs_stop rescue nil
      end
    end
  end
end
