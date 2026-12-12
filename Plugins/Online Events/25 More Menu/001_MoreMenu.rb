#===============================================================================
# "More" on the pause menu: Encounters, SERVER, Shadow Log and Wanted live in
# here instead of the main list. They're moved over each time the menu opens
# (MOVED), so it doesn't matter which plugin added them or when. Each keeps its
# own condition, description and effect; an effect that closes the menu (like
# SERVER > Trade) closes it from here too.
#===============================================================================
module PauseMore
  MOVED = [:encounters, :server, :shadow_log, :outlaw_wanted]

  module_function

  def gather
    found = {}
    MenuHandlers.each(:pause_menu) { |option, hash| found[option] = hash if MOVED.include?(option) }
    found.each do |option, hash|
      MenuHandlers.remove(:pause_menu, option)
      MenuHandlers.add(:pause_more, option, hash)
    end
  end

  # the submenu, in the pause menu's own window; true = the menu closes
  def show(menu)
    saved = $game_temp.menu_last_choice
    $game_temp.menu_last_choice = 0
    closed = false
    loop do
      names = []
      hashes = []
      MenuHandlers.each_available(:pause_more) do |_option, hash, name|
        names << name
        hashes << hash
      end
      names << _INTL("Back")
      hashes << { "desc" => _INTL("Back to the menu") }
      choice = menu.pbShowCommands(names, hashes)
      if choice < 0 || choice >= names.length - 1
        pbPlayCloseMenuSE if choice < 0
        break
      end
      closed = hashes[choice]["effect"].call(menu) ? true : false
      break if closed
    end
    $game_temp.menu_last_choice = saved   # the cursor goes back to "More"
    closed
  end
end

class PokemonPauseMenu
  alias _more_pbStartPokemonMenu pbStartPokemonMenu unless method_defined?(:_more_pbStartPokemonMenu)

  def pbStartPokemonMenu
    PauseMore.gather
    _more_pbStartPokemonMenu
  end
end

MenuHandlers.add(:pause_menu, :more, {
  "name"   => _INTL("More"),
  "order"  => 75,
  "desc"   => _INTL("Encounters, the server, and more"),
  "effect" => proc { |menu|
    pbPlayDecisionSE
    next PauseMore.show(menu)
  }
})
