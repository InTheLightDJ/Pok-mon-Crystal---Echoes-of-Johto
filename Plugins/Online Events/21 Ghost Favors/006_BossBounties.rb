#===============================================================================
# Boss Bounties (server: handlers/boss_bounties.js)
#
# The Battle Tower lobby's poster (pbBattleTowerBoard) now asks: the Battle
# Tower's score boards, or this week's Boss Bounties. The bounties are claimed
# by the server as you go (it watches the blood boss battles); a claim pops up
# here as a text box when you're free.
#===============================================================================
module BossBounties
  @notes = []

  class << self
    def online?; defined?(NetworkAuth) && NetworkAuth.logged_in?; end

    def claimed(d)
      @notes << _INTL("Boss Bounty complete!\n{1} (+{2} tokens)", d["text"].to_s, d["tokens"].to_i) if d.is_a?(Hash)
    end

    def tick
      return if @notes.empty? || !$scene.is_a?(Scene_Map) || $game_temp.in_battle || $game_temp.message_window_showing ||
                $game_system.map_interpreter.running?
      pbMessage(@notes.shift)
    end

    def fetch
      got = nil
      cb = NetworkClient.on("bounty_board") { |d| got = d }
      NetworkClient.send_msg({ action: "bounty_board" })
      90.times do
        Graphics.update
        NetworkClient.update
        break if got
      end
      NetworkClient.remove("bounty_board", cb)
      got
    end

    def show
      unless online?
        pbMessage(_INTL("Connect to the server to see the Boss Bounties."))
        return
      end
      b = fetch
      unless b
        pbMessage(_INTL("The bounty board couldn't be loaded. Try again in a moment."))
        return
      end
      left = b["ends_in"].to_i
      days = left / 86_400
      hours = (left % 86_400) / 3600
      pbMessage(_INTL("BOSS BOUNTIES\nNew bounties in {1}d {2}h. Each one pays once a week, to everyone who does it.", days, hours))
      (b["bounties"] || []).each do |x|
        mark = x["done"] ? _INTL("[DONE] ") : ""
        prog = x["need"] ? _INTL(" ({1}/{2})", x["hits"].to_i, x["need"].to_i) : ""
        who  = x["claimed"].to_i > 0 ? _INTL("\nClaimed by {1} trainer(s) so far.", x["claimed"].to_i) : ""
        pbMessage(_INTL("{1}{2}{3} - {4} tokens{5}", mark, x["text"].to_s, prog, x["tokens"].to_i, who))
      end
    end
  end
end

NetworkClient.on("bounty_claimed") { |d| BossBounties.claimed(d) }
EventHandlers.add(:on_frame_update, :boss_bounties, proc { BossBounties.tick })

# the Battle Tower poster: its boards, or the bounties
alias _boss_bounties_pbBattleTowerBoard pbBattleTowerBoard unless defined?(_boss_bounties_pbBattleTowerBoard)
def pbBattleTowerBoard
  cmds = [_INTL("Tower Score Boards"), _INTL("Boss Bounties"), _INTL("Cancel")]
  case pbMessage(_INTL("Which board?"), cmds, 3)
  when 0 then _boss_bounties_pbBattleTowerBoard
  when 1 then BossBounties.show
  end
end
