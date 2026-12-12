#===============================================================================
# The Shadow Log: every Pokémon a Ghost Ball has turned Shadow
# (09 Ghost Trainer/005_GhostBall.rb calls GhostBallLog.record)
#
# The list keeps itself up to date: it's every species with a Shadow look
# (Graphics/Pokemon/<SPECIES> SHADOW.png, the Scavenger Hunt's pictures) plus
# every SHADOW<species> species (SHADOWLUGIA). Add a picture or a species and
# it's in the log. Milestones (LOG_REWARDS) give Ghost Balls once each, and
# filling the whole log gives a Master Ball (once; new entries added later
# just make it a bigger collection).
#
# Pause menu: "Shadow Log" (once you own a Ghost Ball or have an entry).
#===============================================================================
class PokemonGlobalMetadata
  attr_writer :ghost_ball_log, :ghost_ball_log_rewards
  def ghost_ball_log; @ghost_ball_log ||= {}; end                 # species => Time it was logged
  def ghost_ball_log_rewards; @ghost_ball_log_rewards ||= []; end # milestones paid out
end

module GhostBallLog
  LOG_REWARDS = [[5, :GHOSTBALL, 2], [15, :GHOSTBALL, 5], [30, :GHOSTBALL, 10]]
  ALL_REWARD  = [:MASTERBALL, 1]
  @waiting = []     # messages for the overworld (it's logged mid-battle)

  class << self
    # every species that can turn Shadow, sorted by Pokédex number
    def all
      @all ||= begin
        list = []
        Dir.glob("Graphics/Pokemon/* SHADOW.png").each do |f|
          sp = File.basename(f, ".png").sub(/ SHADOW\z/, "").to_sym
          list << sp if GameData::Species.exists?(sp)
        end
        GameData::Species.each_species do |s|
          next unless s.species.to_s.start_with?("SHADOW")
          base = s.id.to_s.sub(/\ASHADOW/, "").to_sym
          list << base if GameData::Species.exists?(base)
        end
        order = {}
        GameData::Species.each_species { |s| order[s.species] ||= order.length }
        list.uniq.sort_by { |sp| order[sp] || 99_999 }
      end
    end

    def log; $PokemonGlobal.ghost_ball_log; end
    def count; all.count { |sp| log[sp] }; end

    def record(species)
      sp = GameData::Species.get(species).species
      return if log[sp]
      log[sp] = Time.now
      n = count
      @waiting << _INTL("{1} was added to your Shadow Log! ({2}/{3})", GameData::Species.get(sp).name, n, all.length)
      LOG_REWARDS.each do |need, item, qty|
        next if n < need || $PokemonGlobal.ghost_ball_log_rewards.include?(need)
        $PokemonGlobal.ghost_ball_log_rewards << need
        @waiting << [item, qty, _INTL("A cold voice whispers: \"{1} shadows... not bad. Take these.\"", need)]
      end
      if n >= all.length && !$PokemonGlobal.ghost_ball_log_rewards.include?(:all)
        $PokemonGlobal.ghost_ball_log_rewards << :all
        @waiting << [ALL_REWARD[0], ALL_REWARD[1], _INTL("Every shadow, collected. The ghosts are... impressed. Something heavy drops into your Bag.")]
      end
    rescue StandardError => e
      echoln("[ShadowLog] #{e.message}") if $DEBUG
    end

    def tick
      return if @waiting.empty? || !$scene.is_a?(Scene_Map) || $game_temp.in_battle ||
                $game_temp.message_window_showing || $game_system.map_interpreter.running?
      w = @waiting.shift
      if w.is_a?(Array)
        pbMessage(w[2])
        pbReceiveItem(w[0], w[1]) if GameData::Item.exists?(w[0])
      else
        pbMessage(w)
      end
    end

    def menu?
      $PokemonGlobal && (log.any? || ($bag && ($bag.has?(:GHOSTBALL) || (GameData::Item.exists?(:SUPERGHOSTBALL) && $bag.has?(:SUPERGHOSTBALL)))))
    end

    def show
      list = all
      cmds = list.map do |sp|
        name = GameData::Species.get(sp).name
        log[sp] ? "#{name}  *" : "#{name}  -"
      end
      cmds << _INTL("Close")
      pbMessage(_INTL("Shadow Log: {1}/{2} shadows found.\\nA Ghost Ball sometimes pulls out a Pokémon's shadow side.", count, list.length))
      idx = 0
      loop do
        idx = pbMessage(_INTL("Shadow Log ({1}/{2}).  * = found", count, list.length), cmds, -1, nil, idx)
        break if idx < 0 || idx >= list.length
        sp = list[idx]
        if log[sp]
          when_s = log[sp].strftime("%Y-%m-%d") rescue "?"
          pbMessage(_INTL("{1}: its shadow side came out on {2}.", GameData::Species.get(sp).name, when_s))
        else
          pbMessage(_INTL("{1}: not yet. Its shadow is still hiding.", GameData::Species.get(sp).name))
        end
      end
    end
  end
end

EventHandlers.add(:on_frame_update, :ghost_ball_log, proc { GhostBallLog.tick })

MenuHandlers.add(:pause_menu, :shadow_log, {
  "name"      => _INTL("Shadow Log"),
  "order"     => 55,
  "condition" => proc { next GhostBallLog.menu? },
  "desc"      => _INTL("Shadows the Ghost Ball pulled out"),
  "effect"    => proc { |menu|
    pbPlayDecisionSE
    GhostBallLog.show
    next false
  }
})
