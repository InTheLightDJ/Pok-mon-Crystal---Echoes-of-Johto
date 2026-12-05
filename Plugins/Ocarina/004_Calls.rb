#===============================================================================
# Ocarina - script calls
#   pbOcarina                     the song builder (BUILD mode)
#   pbOcarina(:live)              straight to playing it live (LIVE mode)
#   pbOcarina(:build, "Name")     open a saved song to edit
#   pbOcarinaPlaySong("Name")     play a saved song and close when it ends
#                                 (false if there's no song by that name)
#   pbOcarinaSongs                the saved songs' names
#   pbOcarinaHasSong?("Name")     true if a song by that name is saved
#   pbOcarinaShared               the songs players shared to the server: pick
#                                 one to listen to (online only)
# The player's own songs are this PC's (ocarina_songs.txt in the save folder).
#===============================================================================
module Ocarina
  # the map's music fades and its BGS stops while the ocarina is out; both come back after
  def self.stage
    old_guard = $itl_radio_guard
    if $game_system
      $game_system.bgm_memorize
      $game_system.bgs_memorize
      $itl_radio_guard = true
      pbBGMFade(0.5)
      $itl_radio_guard = old_guard
    end
    Audio.bgs_stop
    yield
  ensure
    Sound.stop(false)
    Audio.bgs_stop
    if $game_system
      $itl_radio_guard = true
      $game_system.bgm_restore
      $itl_radio_guard = old_guard
      $game_system.bgs_restore
    end
  end

  def self.open(mode = :build, song = nil, autoplay = false)
    # the fade's black goes UNDER the ocarina's screen (99_990), or it hides it
    stage { pbFadeOutIn(99_980) { Screen.new(mode, song, autoplay).main } }
  end

  # the shared songs: pick one, listen (LISTEN screen), back to the list.
  # screen: the ocarina screen it's opened from (shows "Asking..." while waiting)
  def self.browse_shared(screen = nil)
    last = 0
    loop do
      fetch = -> { Online.list }
      songs = screen ? screen.busy(_INTL("Asking the server...")) { fetch.call } : fetch.call
      unless songs
        pbMessage(_INTL("The server didn't answer. Try again in a moment."))
        return
      end
      if songs.empty?
        pbMessage(_INTL("Nobody has shared a song yet."))
        return
      end
      cmds = songs.map { |s| Online.label(s) } + [_INTL("Back")]
      i = pbMessage(_INTL("Shared songs ({1}). Which one?", songs.length), cmds, -1, nil, [last, songs.length - 1].min)
      return if i.nil? || i < 0 || i >= songs.length
      last = i
      song = screen ? screen.busy(_INTL("Getting the song...")) { Online.get(songs[i][:id]) } : Online.get(songs[i][:id])
      if song == :missing
        pbMessage(_INTL("That song isn't shared any more."))
      elsif song.nil?
        pbMessage(_INTL("The server didn't answer. Try again in a moment."))
      elsif song[:notes].none? { |n| !n.rest }
        pbMessage(_INTL("That song has no notes."))
      else
        Screen.new(:build, nil, false, song).main
      end
    end
  end
end

def pbOcarina(mode = :build, song = nil)
  Ocarina.open(mode, song)
end

def pbOcarinaPlaySong(name)
  return false unless Ocarina.songs.key?(name.to_s)
  Ocarina.open(:build, name.to_s, true)
  true
end

def pbOcarinaSongs
  Ocarina.songs.keys
end

def pbOcarinaHasSong?(name)
  Ocarina.songs.key?(name.to_s)
end

def pbOcarinaShared
  unless Ocarina::Online.online?
    pbMessage(_INTL("You need to be online to listen to shared songs."))
    return
  end
  Ocarina.stage { Ocarina.browse_shared }
end
