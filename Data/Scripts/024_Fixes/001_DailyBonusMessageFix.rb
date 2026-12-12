#===============================================================================
# By InTheLight
# Daily login bonus: "Daily Login Bonus! You received ..." waits for the
# overworld.
# NetworkAuth._try_login (Data/Scripts/023_Networking/002_NetworkAuth.rb)
# showed it right after the wheel, still inside the login: on Continue that's
# before the map is up, just as the chat window (Edge) opens and takes focus,
# and the message box could freeze blank. Now the wheel hands its result here
# instead (the login sees no result and shows nothing), and it's shown once
# the player is back in normal overworld control and the chat window has had
# MESSAGE_DELAY seconds to open - the same way the update notice waits.
#===============================================================================
module DailyBonusMessage
  MESSAGE_DELAY = 3.0   # seconds in the overworld before the message

  @pending = nil
  @since   = nil
  class << self
    attr_reader :pending

    def pending=(result)
      @pending = result
      @since = nil
    end

    # true once the overworld has been free for MESSAGE_DELAY seconds
    def ready?
      @since ||= System.unscaled_uptime
      System.unscaled_uptime - @since >= MESSAGE_DELAY
    end

    def show(r)
      if r['item_id']
        if r['tier'].to_s == "jackpot"
          pbMEPlay("Slots big win") rescue nil
          pbMessage(_INTL("JACKPOT!!\nYou received {1}!", DailyPrize.text(r)))
        else
          pbMessage(_INTL("Daily Login Bonus!\nYou received {1}!", DailyPrize.text(r)))
        end
        DailyPrize.open_packs
      elsif r['tokens'].to_i > 0
        t = r['tokens'].to_i
        pbMessage(_INTL("Daily Login Bonus!\nYou received +{1} Server Token{2}!", t, t == 1 ? '' : 's'))
      end
    end
  end
end

class Scene_DailyWheel
  alias _bonus_msg_main main unless method_defined?(:_bonus_msg_main)
  def main
    _bonus_msg_main
    DailyBonusMessage.pending = @result if @result && !@result['error']
    @result = nil
  end
end

EventHandlers.add(:on_frame_update, :show_daily_bonus_message, proc {
  # a jackpot TCG pack saved but never opened (game closed before the message)
  leftover = !DailyBonusMessage.pending && $PokemonGlobal && $PokemonGlobal.daily_tcg_packs > 0
  next unless DailyBonusMessage.pending || leftover
  next unless $scene.is_a?(Scene_Map)
  next if $game_temp.in_menu || $game_temp.in_battle || $game_temp.message_window_showing
  next if $game_player.move_route_forcing || pbMapInterpreterRunning?
  next unless DailyBonusMessage.ready?
  if leftover
    DailyBonusMessage.pending = nil   # resets the wait for next time
    DailyPrize.open_packs
    next
  end
  r = DailyBonusMessage.pending
  DailyBonusMessage.pending = nil
  DailyBonusMessage.show(r) rescue nil
})
