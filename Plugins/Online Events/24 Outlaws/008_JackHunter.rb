#===============================================================================
# JACK101 the bounty hunter (server: handlers/jack.js "Bounty hunting")
#
# He goes after anyone with a $10,000+ bounty on his map or the next one, and
# tracks down anyone with $50,000+ wherever they are (never in Ghost Town or
# the other safe places). When he first spots you: a "!" over him (14 Minigame
# Jack draws him; jack_fx "hunt_spot"), then he holds still a beat so you can
# turn and run. When he catches up (next to you)
# the server sends jack_hunt: fight his team (at your level) or come quietly.
#   lose / come quietly -> jailed (outlaw_busted, hunter "jack")
#   win                 -> another crime (outlaw_crime assault, hunter "jack")
# Then he leaves you be for an hour or two (the server keeps the clock).
#===============================================================================
module JackHunter
  BUSY_AFTER   = 4.0     # seconds your game can't show it (a menu, a cutscene): he waits

  @pending = nil
  @got_at  = 0

  class << self
    def queue(d)
      @pending = d
      @got_at = System.uptime
    end

    def reply(d, outcome)
      NetworkClient.send_msg({ action: "jack_hunt_result", id: d["id"].to_s, outcome: outcome })
    end

    def tick
      return unless @pending
      if Outlaw.free? && !$game_player.moving?
        d = @pending
        @pending = nil
        run(d)
      elsif System.uptime - @got_at > BUSY_AFTER
        reply(@pending, "busy")
        @pending = nil
      end
    end

    # he spotted someone: the "!" (and its sound if it's you); he holds still a beat
    def spotted(d)
      c = MinigameJack.char
      c.animation_id = Settings::EXCLAMATION_ANIMATION_ID if c
      return unless d["target"].to_s.casecmp?(NetworkAuth.username.to_s)
      pbSEPlay("Exclaim") rescue nil
    end

    def say(text)
      pbMessage(_INTL("{1}: {2}", JACK_NAME, text))
    end

    def run(d)
      c = MinigameJack.char
      if c
        c.animation_id = Settings::EXCLAMATION_ANIMATION_ID
        pbTurnTowardEvent($game_player, c) rescue nil
      end
      pbSEPlay("Exclaim") rescue nil
      bounty = d["bounty"].to_i
      say(["yo. ${1} on ur head? thats mine lol", "found u. ${1} bounty, easy money",
           "${1}... ur coming with me"].sample.sub("{1}", bounty.to_s_formatted))
      unless $player.party.any? { |p| p && !p.egg? && p.hp > 0 }
        say("no pokemon left? ok ur coming quietly")
        reply(d, "surrender")
        NetworkClient.send_msg({ action: "outlaw_busted", hunter: "jack", surrender: true })
        return
      end
      cmds = [_INTL("Fight"), _INTL("Surrender")]
      if pbMessage(_INTL("Come quietly and you'll get less time. Fight, and it's another crime if you win..."), cmds, 2) == 1
        say("smart lol")
        reply(d, "surrender")
        NetworkClient.send_msg({ action: "outlaw_busted", hunter: "jack", surrender: true })
        return
      end
      setBattleRule("canLose")
      outcome = TrainerBattle.start_core(trainer(d))
      if outcome == Battle::Outcome::WIN
        say(["gg... ill be back", "ok ok ur good. for now", "ugh. this isnt over"].sample)
        reply(d, "jack_lost")
        NetworkClient.send_msg({ action: "outlaw_crime", kind: "assault", hunter: "jack" })
      else
        say(["gotcha lol. off to jail", "gg. jail time", "easy money"].sample)
        reply(d, "jack_won")
        NetworkClient.send_msg({ action: "outlaw_busted", hunter: "jack", surrender: false })
      end
    end

    # his team, at least your level (a bounty hunter doesn't come under-leveled), perfect IVs
    def trainer(d)
      tt = d["trainer"].to_s.to_sym
      tt = :POKEMONTRAINER_Ethan unless GameData::TrainerType.exists?(tt)
      t = NPCTrainer.new(JACK_NAME, tt)
      top = $player.party.select { |p| p && !p.egg? }.map(&:level).max || 10
      team = Array(d["team"]).map { |s, l| [s.to_s.to_sym, l.to_i] }.select { |s, _| GameData::Species.exists?(s) }
      team = [[:PIDGEOT, top]] if team.empty?
      t.party = team.first(6).map do |s, l|
        pkmn = Pokemon.new(s, [[l, top].max, 100].min, t)
        GameData::Stat.each_main { |st| pkmn.iv[st.id] = Pokemon::IV_STAT_LIMIT }
        pkmn.calc_stats
        pkmn
      end
      t.lose_text = "gg"
      t
    end
  end
end

# his "!" when he spots an outlaw (14 Minigame Jack handles the rest of his fx)
module MinigameJack
  class << self
    alias jack_hunt_fx fx unless method_defined?(:jack_hunt_fx)

    def fx(d)
      return JackHunter.spotted(d) if d["kind"] == "hunt_spot"
      jack_hunt_fx(d)
    end
  end
end

NetworkClient.on("jack_hunt") { |d| JackHunter.queue(d) }
EventHandlers.add(:on_frame_update, :jack_hunter, proc { JackHunter.tick })
