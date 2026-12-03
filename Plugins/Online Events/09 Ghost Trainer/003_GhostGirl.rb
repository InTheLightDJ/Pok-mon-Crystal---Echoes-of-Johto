#===============================================================================
# The Ghost Girl (server: handlers/ghost_girl.js, ghost_couple.js)
#
# The Ghost Guy's girlfriend. In the game she's a copy of him (GhostTrainer,
# 001_GhostTrainer.rb) with her own packets: ghost_girl_state (her walk),
# ghost_girl_found / ghost_girl_engage / ghost_girl_won / ghost_girl_reward
# (her battle), ghost_girl_tag (her chases, hide and seek) and ghost_girl_carry
# / ghost_girl_carry_drop (her Ghost Air). She logs out now and then
# (ghost_girl_state with active false: she's gone). She wears her own
# sprite (GHOST_GIRL_CHARSET), and GHOST_GIRL_TYPE in battle.
#
# ghost_fx (ghost_couple.js) is the couple's talk over their heads, and the
# people near a ghost seeing one: { kind: "convo", lines: [[who, text]...],
# npc: [x, y] }, who g: him, gg: her, n: the person at npc (or the nearest one).
# A line by someone not on this map: the whole convo is skipped.
#===============================================================================
GHOST_GIRL_CHARSET  = "trainer_POKEMONTRAINER_GHOSTGIRL2"   # her own sprite (falls back to his if it's missing)
GHOST_GIRL_TYPE     = :GHOSTGIRL2        # her battle look ("GhostGirl ???")
GHOST_GIRL_MAD_TYPE = :GHOSTGIRL3        # ...when she's mad at you (sulking or enemy): her red look
# her other looks are wardrobe characters players win off her (server: ghost_trainer.js WIN_SKINS):
#   316 Ember Hex (POKEMONTRAINER_312)  317 GhostGirl  318 Scorned GhostGirl  319 Moonlit GhostGirl

GHOST_GIRL_CFG = {
  key: :GHOSTGIRL, char_name: "Ghost Girl (airborne)", move_speed: GHOST_TRAINER_MOVE_SPEED + 1,   # 0.125 s a tile: MS_PER_TILE 125 on the server
  charset: (pbResolveBitmap("Graphics/Characters/#{GHOST_GIRL_CHARSET}") rescue nil) ? GHOST_GIRL_CHARSET : GHOST_TRAINER_CHARSET,
  found: "ghost_girl_found", won: "ghost_girl_won", engage: "ghost_girl_engage", reward: "ghost_girl_reward",
  tag: "ghost_girl_tag", who: "The Ghost Girl", caught: "She's carrying you off to {2}...", dropped: "dropped you off in {2}!"
}

# her copy of the Ghost Guy's module: the same walk, battle, chase and carry,
# her own state and packets
GhostGirl = GhostTrainer.clone
GhostGirl.define_singleton_method(:cfg) { GHOST_GIRL_CFG }
# her name in messages ("GhostGirl ??? drifts right through you...")
GhostGirl.define_singleton_method(:name) do
  tt = GameData::TrainerType.try_get(GHOST_GIRL_TYPE)
  tt ? "#{tt.name} #{GHOST_TRAINER_NAME}" : "Ghost Girl"
end
[:@state, :@char, :@sprite, :@watch, :@played_anim, :@tagged, :@carry_msg, :@dropped_msg, :@status_sprite, :@status_vp, :@status_txt].each { |v| GhostGirl.instance_variable_set(v, nil) }
GhostGirl.instance_variable_set(:@battle_triggered, false)
GhostGirl.instance_variable_set(:@quiet_until, 0)

# Her team: his kind (Ghost and Dark types, level 100, a glitch ace), with
# GHOST_GIRL_SHADOWS of them Shadow Pokémon. Mad at you (the server says so:
# her meter at Sulking or Enemy): one of them is a blood Pokémon too.
GHOST_GIRL_SHADOWS = 2
GHOST_GIRL_BLOOD   = [:BLOODMEWTWO, :BLOODCELEBI, :BLOODMELOETTA, :BLOODDEOXYS, :BLOODCRESSELIA, :BLOODSUICUNE,
                      :BLOODLUGIA, :BLOODDARKRAI, :BLOODROTOM, :BLOODHOOH, :BLOODJIRACHI]
GhostGirl.define_singleton_method(:make_trainer) do
  mad   = @engage && @engage["mad"] == true
  type  = mad ? GHOST_GIRL_MAD_TYPE : GHOST_GIRL_TYPE
  type  = GHOST_TRAINER_TYPE unless GameData::TrainerType.exists?(type)
  trainer = NPCTrainer.new(GHOST_TRAINER_NAME, type)
  blood = mad ? GHOST_GIRL_BLOOD.select { |s| GameData::Species.exists?(s) } : []
  size  = GHOST_TRAINER_TEAM_SIZE - (blood.empty? ? 0 : 1)
  aces  = GHOST_TRAINER_ACES.select { |s| GameData::Species.exists?(s) }
  party = team_pool.sample(size).map { |s| tuned(Pokemon.new(s, GHOST_TRAINER_LEVEL, trainer)) }
  party.sample(GHOST_GIRL_SHADOWS).each { |pk| pk.makeShadow rescue nil }
  party.insert(rand(party.length + 1), tuned(Pokemon.new(blood.sample, GHOST_TRAINER_LEVEL, trainer))) unless blood.empty?
  party << tuned(Pokemon.new(aces.sample, GHOST_TRAINER_LEVEL, trainer)) unless aces.empty?
  trainer.party = party
  trainer.lose_text = mad ? "Hmph! ...fine. You win. This time." : "Teehee~ good battle!"
  trainer
end

NetworkClient.on("ghost_girl_state") { |d| GhostGirl.set_state(d) }
NetworkClient.on("ghost_girl_watch") { |_d| GhostGirl.toggle_watch unless GhostGirl.carried? }   # admin GirlWatch
NetworkClient.on("ghost_girl_carry") { |d| GhostGirl.carry(d) }
NetworkClient.on("ghost_girl_carry_drop") { |d| GhostGirl.carry_drop(d) }
EventHandlers.add(:on_enter_map, :ghost_girl, proc { |_old_map_id| GhostGirl.destroy_sprite })
EventHandlers.add(:on_frame_update, :ghost_girl, proc { GhostGirl.watch_tick; GhostGirl.tick })

#===============================================================================
# The couple's talk (and the people who see them): bubbles, as Minigame Jack's
#===============================================================================
module GhostCouple
  @bubbles = []
  @talks   = []      # [[at (uptime), character, text, life], ...]

  class << self
    def ghost_char(mod)
      c = mod.instance_variable_get(:@char)
      c && c.map == $game_map && c.opacity > 0 ? c : nil
    end

    # the person at (x, y), or the nearest one within 3 tiles with a sprite
    def find_person(x, y)
      best = nil
      bd = 4
      $game_map.events.each_value do |e|
        next if e.character_name.to_s.empty? || e.transparent || e.opacity == 0
        d = (e.x - x).abs + (e.y - y).abs
        if d < bd
          best = e
          bd = d
        end
      end
      best
    end

    def fx(d)
      return unless d["kind"] == "convo" && $scene.is_a?(Scene_Map) && defined?(JackBubble)
      xy  = d["npc"]
      npc = xy && find_person(xy[0].to_i, xy[1].to_i)
      guy = ghost_char(GhostTrainer)
      girl = ghost_char(GhostGirl)
      lines = Array(d["lines"])
      return if lines.any? { |who, _| who == "n" } && !npc
      return if lines.any? { |who, _| who == "g" } && !guy
      return if lines.any? { |who, _| who == "gg" } && !girl
      t = System.uptime + 0.3
      lines.each do |who, text|
        target = case who
                 when "n"  then npc
                 when "g"  then guy
                 when "gg" then girl
                 end
        next unless target
        JackBubble.pieces(text.to_s).each do |piece|
          life = JackBubble.life_for(piece)
          @talks << [t, target, piece, life]
          t += life
        end
      end
    end

    def update
      unless $scene.is_a?(Scene_Map)
        @bubbles.each(&:dispose)
        @bubbles.clear
        @talks.clear
        return
      end
      now = System.uptime
      while (t = @talks.first) && t[0] <= now
        @talks.shift
        @bubbles << JackBubble.new(t[1], t[2], t[3] || 1.8)
      end
      @bubbles.each(&:update)
      @bubbles.reject!(&:disposed?)
    end

    def clear
      @bubbles.each(&:dispose)
      @bubbles.clear
      @talks.clear
    end
  end
end

NetworkClient.on("ghost_fx") { |d| GhostCouple.fx(d) }
EventHandlers.add(:on_enter_map, :ghost_couple, proc { |_old_map_id| GhostCouple.clear })
EventHandlers.add(:on_frame_update, :ghost_couple, proc { GhostCouple.update })
