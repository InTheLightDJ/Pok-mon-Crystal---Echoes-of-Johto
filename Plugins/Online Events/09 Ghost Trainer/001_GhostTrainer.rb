#===============================================================================
# The Ghost Guy (server: handlers/ghost_trainer.js)
#
# A trainer (POKEMONTRAINER_305) who always walks around the world, through
# everything, the way the Scavenger Hunt's boss flies (002_ShadowLugia.rb):
# the server sends his walk over his current map (ghost_trainer_state) and
# every game plays it from the same clock. Every hour he may teleport to the
# other region: he stands still, the Teleport animation plays and he fades
# away (teleport_out), then fades in on a map in the other region (arrive).
#
# Walking into him (or him into you) starts a battle against a level 100 team
# of Ghost and Dark types picked each battle, with a glitch Pokémon as his
# ace. The server checks the battle and gives the prizes for a win (once an
# hour per player; until then he passes through you).
#
# "Hey Ghostguy catch me!" in chat (server: ghost_helper.js): he chases that
# player; touching them (ghost_tag) catches them. Caught, they're hidden and
# can't move, the camera follows him (as GhostWatch) to Goldenrod or Saffron,
# and he drops them there (ghost_carry / ghost_carry_drop). No battles with
# him while he's chasing or carrying someone.
#
# Hide and seek / Ghost Air (ghost_helper.js): while he's hiding (hide), the
# first player to walk into him finds him (ghost_tag; no battle). A Ghost Air
# ride is a carry like the one above, that the player paid for.
#===============================================================================
GHOST_TRAINER_TYPE       = :POKEMONTRAINER_305
GHOST_TRAINER_NAME       = "???"
GHOST_TRAINER_CHARSET    = "trainer_POKEMONTRAINER_305"
GHOST_TRAINER_SUPER_CHARSET = "trainer_POKEMONTRAINER_SUPERGHOST"   # his Super form (server: ghost_trainer.js goSuper)
GHOST_TRAINER_MOVE_SPEED = 3        # 0.25 s a tile: must match MS_PER_TILE (250) on the server
GHOST_TRAINER_OPACITY    = 210      # a little see-through
GHOST_TRAINER_LEVEL      = 100
GHOST_TRAINER_TEAM_SIZE  = 5        # plus the ace
GHOST_TRAINER_ACES       = [:BURRIEDALIVE, :DARKMEW, :FOSSEL, :FOSSIL, :MISSIGNO, :GHOST, :GHOSTLY]
GHOST_TRAINER_TELEPORT_OUT_MS = 2500   # must match TELEPORT_OUT_MS on the server
GHOST_TRAINER_ARRIVE_MS       = 2000   # must match ARRIVE_MS on the server
# his packets and words (the Ghost Girl, 003_GhostGirl.rb, is a copy of this
# module with her own)
GHOST_TRAINER_CFG = {
  key: :GHOSTGUY, char_name: "Ghost Guy (airborne)", charset: GHOST_TRAINER_CHARSET,
  found: "ghost_trainer_found", won: "ghost_trainer_won", engage: "ghost_trainer_engage", reward: "ghost_trainer_reward",
  tag: "ghost_tag", who: "The Ghost Guy", caught: "He's carrying you off to {2}...", dropped: "dropped you off in {2}!"
}

module GhostTrainer
  # { map_id:, path:, ms_per_tile:, exit_dir:, teleport_out:, arrive:, started: }
  @state  = nil
  @char   = nil
  @sprite = nil
  @battle_triggered = false
  @quiet_until = 0          # System.unscaled_uptime: he passes through until then
  @played_anim = nil        # the plan whose Teleport animation was played

  class << self
    attr_reader :state

    def cfg; GHOST_TRAINER_CFG; end

    def active?; !@state.nil?; end

    def name
      tt = GameData::TrainerType.try_get(GHOST_TRAINER_TYPE)
      tt ? "#{tt.name} #{GHOST_TRAINER_NAME}" : GHOST_TRAINER_NAME
    end

    def set_state(d)
      return clear if !d["active"]
      @state = { map_id: d["map_id"].to_i, path: d["path"].map { |p| p.map(&:to_i) },
                 ms_per_tile: [d["ms_per_tile"].to_i, 1].max, exit_dir: d["exit_dir"].to_i,
                 teleport_out: d["teleport_out"] == true, arrive: d["arrive"] == true,
                 chase: d["chase"], carrying: d["carrying"], hide: d["hide"] == true, super: d["super"] == true,
                 doing: d["doing"].to_s, doing_left: d["doing_left"].to_i, doing_at: System.unscaled_uptime,
                 started: System.unscaled_uptime - (d["elapsed_ms"].to_i / 1000.0) }
      @tagged = false unless @state[:chase] || @state[:hide]
      @char.character_name = charset if @char
      # a new walk: drawn afresh, unless it's on the map he's on (he just carries
      # on from where he is: no snap mid-step, as the Ghost Girl re-aims after
      # him every moment while following) or he's still stepping across onto
      # this map
      return if @char && !@sprite&.disposed? && !@state[:arrive] && @char.map.map_id == @state[:map_id]
      destroy_sprite unless @char && @char.moving? && @char.map.map_id != @state[:map_id] && !@state[:arrive]
    end

    def clear
      @state = nil
      destroy_sprite
    end

    def elapsed_ms
      ((System.unscaled_uptime - @state[:started]) * 1000).to_i
    end

    def duration_ms
      s = @state
      ms = s[:exit_dir] > 0 ? s[:ms_per_tile] : 0
      s[:path].each_with_index do |(x, y, wait), i|
        ms += wait
        q = s[:path][i + 1]
        ms += ((q[0] - x).abs + (q[1] - y).abs) * s[:ms_per_tile] if q
      end
      ms
    end

    # where he is (as the Shadow Lugia's flight); ahead = a tile's time from now
    def position(ahead = false)
      s = @state
      ms = elapsed_ms
      ms += s[:ms_per_tile] if ahead
      ShadowLugia.position_at(s[:path], s[:ms_per_tile], ms, s[:exit_dir])
    end

    # how see-through he is now: fading out at the end of a teleport_out walk,
    # fading in at the start of an arrive one
    def opacity
      ms = elapsed_ms
      if @state[:teleport_out]
        gone_at = duration_ms - GHOST_TRAINER_TELEPORT_OUT_MS + 700
        return (GHOST_TRAINER_OPACITY * (1 - ((ms - gone_at) / 1000.0).clamp(0, 1))).round
      elsif @state[:arrive]
        return (GHOST_TRAINER_OPACITY * ((ms - 400) / 1000.0).clamp(0, 1)).round
      end
      GHOST_TRAINER_OPACITY
    end

    # the map animation called "Teleport" (16 in this game)
    def teleport_anim_id
      @teleport_anim_id ||= begin
        anims = load_data("Data/Animations.rxdata")
        anims.index { |a| a && a.name == "Teleport" } || 16
      rescue StandardError
        16
      end
    end

    # the Teleport animation, once, as he starts to vanish or appears
    def play_teleport_anim
      return if @played_anim.equal?(@state)
      ms = elapsed_ms
      at = if @state[:teleport_out]
             duration_ms - GHOST_TRAINER_TELEPORT_OUT_MS
           elsif @state[:arrive]
             0
           end
      return unless at && ms >= at && ms < at + 1500
      @played_anim = @state
      @char.animation_id = teleport_anim_id
    end

    #---------------------------------------------------------------------------
    # Him on the map
    #---------------------------------------------------------------------------
    def host_map
      id = @state[:map_id]
      return $game_map if $game_map&.map_id == id
      return $map_factory.getMapNoAdd(id) if $map_factory&.hasMap?(id)
      nil
    end

    def destroy_sprite
      @sprite&.dispose
      @sprite = nil
      @char = nil
    end

    def tick
      return destroy_sprite unless @state && $scene.is_a?(Scene_Map) && NetworkAuth.logged_in?
      map = host_map
      # still stepping across onto his new map: finish that step first
      if @char && @char.map != map && @char.moving? && !@sprite.disposed?
        @char.update
        @sprite.update
        return
      end
      return destroy_sprite unless map
      if !@char || @char.map != map || @sprite.disposed?
        destroy_sprite
        vp = Spriteset_Map.viewport
        return unless vp
        @char = GhostTrainerCharacter.new(map, charset, cfg)
        @char.moveto(*position[0, 2])
        @sprite = Sprite_Character.new(vp, @char)
      end
      @char.fly_to(*position(true)) unless @char.moving?
      @char.opacity = opacity
      play_teleport_anim
      @char.update
      @sprite.update
      check_trigger
      follow_camera
    end

    #---------------------------------------------------------------------------
    # Watching him (admin "GhostWatch" chat command): the camera follows him
    # from map to map, the player is hidden and can't move; Back stops it and
    # puts the player back where they were
    #---------------------------------------------------------------------------
    def watching?; !@watch.nil?; end

    def toggle_watch
      watching? ? stop_watch : start_watch
    end

    def start_watch
      return if watching? || !@state || !$scene.is_a?(Scene_Map)
      follower = defined?(FollowingPkmn) && $PokemonGlobal.follower_toggled
      @watch = { map_id: $game_map.map_id, x: $game_player.x, y: $game_player.y,
                 dir: $game_player.direction, follower: follower,
                 menu_disabled: $game_system.menu_disabled }
      FollowingPkmn.toggle_off(false) if follower
      $game_player.transparent = true
      $game_system.menu_disabled = true
    end

    def stop_watch
      w = @watch or return
      @watch = nil
      $game_player.transparent = false
      $game_system.menu_disabled = w[:menu_disabled]
      transfer_player(w[:map_id], w[:x], w[:y], w[:dir])
      FollowingPkmn.toggle_on(false) if w[:follower]
    end

    def transfer_player(map_id, x, y, dir = 2)
      $game_temp.player_new_map_id    = map_id
      $game_temp.player_new_x         = x
      $game_temp.player_new_y         = y
      $game_temp.player_new_direction = dir
      $game_temp.player_transferring  = true
    end

    def me?(name)
      name && NetworkAuth.logged_in? && name.to_s.downcase == NetworkAuth.username.to_s.downcase
    end

    def carried?; watching? && @watch[:carried]; end

    # caught: hidden, can't move, the camera follows him
    def carry(d)
      return unless me?(d["username"])
      start_watch
      return unless @watch
      @watch[:carried] = true
      @watch[:place] = d["place"].to_s
      $game_screen.start_flash(Color.new(180, 140, 255, 200), 12) if $game_screen
      pbSEPlay("Battle recall") if FileTest.audio_exist?("Audio/SE/Battle recall")
      @carry_msg = true
    end

    # he let go: there (watching put back where they were: here instead)
    def carry_drop(d)
      return unless carried?
      @watch[:map_id] = d["map_id"].to_i
      @watch[:x] = d["x"].to_i
      @watch[:y] = d["y"].to_i
      @watch[:dir] = 2
      @dropped_msg = [d["map_id"].to_i, d["place"].to_s]
      stop_watch
    end

    def carry_messages
      return unless $scene.is_a?(Scene_Map) && !$game_temp.player_transferring && !$game_system.map_interpreter.running? &&
                    !$game_temp.message_window_showing && !$game_temp.in_menu
      if @carry_msg && carried?
        @carry_msg = false
        pbMessage(_INTL("{1} caught you!\n" + cfg[:caught], cfg[:who], @watch[:place]))
      elsif @dropped_msg && $game_map.map_id == @dropped_msg[0]
        place = @dropped_msg[1]
        @dropped_msg = nil
        pbMessage(_INTL("{1} " + cfg[:dropped], cfg[:who], place))
      end
    end

    #---------------------------------------------------------------------------
    # Watching: what he's up to (the server says: doing, doing_left), top left
    #---------------------------------------------------------------------------
    def status_text
      s = @state or return nil
      head = cfg[:who].to_s.sub(/\AThe /, "")
      if s[:doing_left] > 0
        left = s[:doing_left] - ((System.unscaled_uptime - s[:doing_at]) * 1000).to_i
        head += left > 0 ? _INTL(" ({1} min left)", (left / 60_000.0).ceil) : _INTL(" (wrapping up)")
      end
      [head, s[:doing].empty? ? _INTL("Wandering") : s[:doing]]
    end

    def status_dispose
      @status_sprite&.dispose
      @status_vp&.dispose
      @status_sprite = @status_vp = @status_txt = nil
    end

    def status_tick
      txt = watching? && !carried? && $scene.is_a?(Scene_Map) ? status_text : nil
      return status_dispose unless txt
      if !@status_sprite || @status_sprite.disposed?
        @status_vp = Viewport.new(0, 0, Graphics.width, 56)
        @status_vp.z = 99_999
        @status_sprite = BitmapSprite.new(Graphics.width, 56, @status_vp)
        @status_txt = nil
      end
      return if @status_txt == txt
      @status_txt = txt
      b = @status_sprite.bitmap
      b.clear
      pbSetSmallFont(b)
      w = [[b.text_size(txt[0]).width, b.text_size(txt[1]).width].max + 16, Graphics.width - 8].min
      b.fill_rect(4, 4, w, 46, Color.new(0, 0, 0, 160))
      name = cfg[:key] == :GHOSTGIRL ? Color.new(255, 160, 210) : Color.new(190, 160, 255)
      pbDrawTextPositions(b, [[txt[0], 12, 6, :left, name, Color.new(40, 20, 50)],
                              [txt[1], 12, 26, :left, Color.new(248, 248, 248), Color.new(40, 40, 40)]])
    end

    def watch_tick
      carry_messages
      status_tick
      return unless watching?
      if @watch[:carried]
        # he isn't carrying me any more and no drop came (3 seconds): let go where he is
        if !@state || !me?(@state[:carrying])
          @watch[:lost] ||= System.unscaled_uptime
          if System.unscaled_uptime - @watch[:lost] > 3
            if @state && @char
              @watch[:map_id] = @state[:map_id]
              @watch[:x], @watch[:y] = position[0, 2]
            end
            return stop_watch
          end
          return
        end
        @watch[:lost] = nil
      elsif !@state || Input.trigger?(Input::BACK)
        return stop_watch
      end
      return if $game_temp.player_transferring || !$scene.is_a?(Scene_Map)
      # he's on another map (walked across, or teleported): go there too
      if $game_map.map_id != @state[:map_id] && !(@char && @char.moving? && @char.map == $game_map)
        transfer_player(@state[:map_id], *position[0, 2])
      end
    end

    def follow_camera
      return unless watching? && @char && @char.map == $game_map
      $game_map.display_x = @char.real_x - Game_Player::SCREEN_CENTER_X
      $game_map.display_y = @char.real_y - Game_Player::SCREEN_CENTER_Y
    end

    # standing on the same tile as him starts the battle (once per meeting)
    def check_trigger
      return if watching?
      return unless @char && @char.map == $game_map
      if @state[:chase] || @state[:carrying] || @state[:hide]
        if (me?(@state[:chase]) || @state[:hide]) && !@tagged && @char.opacity >= GHOST_TRAINER_OPACITY / 2 && (($game_player.x - @char.x).abs + ($game_player.y - @char.y).abs) <= 1
          @tagged = true
          NetworkClient.send_msg({ action: cfg[:tag], map_id: $game_map.map_id })
        end
        # walked off: may tag again (if the server didn't count that one)
        @tagged = false if (($game_player.x - @char.x).abs + ($game_player.y - @char.y).abs) > 2
        return
      end
      here = $game_player.x == @char.x && $game_player.y == @char.y && @char.opacity >= GHOST_TRAINER_OPACITY / 2
      if !here
        @battle_triggered = false
      elsif !@battle_triggered && !$game_system.map_interpreter.running? && !$game_temp.in_menu &&
            !$game_temp.message_window_showing
        @battle_triggered = true
        # Options > Ghost Battles Off: walk right through them
        start_battle if System.unscaled_uptime >= @quiet_until && $PokemonSystem.ghost_battles == 0
      end
    end

    #---------------------------------------------------------------------------
    # The battle
    #---------------------------------------------------------------------------
    # Ghost and Dark types that don't evolve further (no legendaries), with a
    # battle sprite
    def team_pool
      @team_pool ||= begin
        pool = []
        GameData::Species.each_species do |sp|
          next unless sp.types.include?(:GHOST) || sp.types.include?(:DARK)
          next if GHOST_TRAINER_ACES.include?(sp.species) || sp.species == :SHADOWLUGIA
          next if sp.has_flag?("Legendary") || sp.has_flag?("Mythical") || sp.has_flag?("UltraBeast")
          next unless sp.get_evolutions(true).empty?
          next unless pbResolveBitmap(sprintf("Graphics/Pokemon/%s", sp.species))
          pool << sp.species
        end
        pool
      end
    end

    def super_form?; @state && @state[:super]; end
    def charset
      super_form? && pbResolveBitmap("Graphics/Characters/#{GHOST_TRAINER_SUPER_CHARSET}") ? GHOST_TRAINER_SUPER_CHARSET : cfg[:charset]
    end

    # the Super form's team: the strongest Ghost/Dark team there is, perfect
    # IVs, full EVs, the right natures, items and moves
    SUPER_TEAM = [
      [:SPECTRIER, :GRIMNEIGH,       :TIMID,   :LIFEORB,      [:NASTYPLOT, :SHADOWBALL, :DARKPULSE, :WILLOWISP],      [:SPECIAL_ATTACK, :SPEED]],
      [:GHOLDENGO, :GOODASGOLD,      :MODEST,  :CHOICESPECS,  [:MAKEITRAIN, :SHADOWBALL, :FOCUSBLAST, :TRICK],        [:SPECIAL_ATTACK, :HP]],
      [:KINGAMBIT, :SUPREMEOVERLORD, :ADAMANT, :BLACKGLASSES, [:SWORDSDANCE, :KOWTOWCLEAVE, :SUCKERPUNCH, :IRONHEAD], [:ATTACK, :HP]],
      [:DRAGAPULT, :CLEARBODY,       :JOLLY,   :CHOICEBAND,   [:DRAGONDARTS, :PHANTOMFORCE, :UTURN, :SUCKERPUNCH],    [:ATTACK, :SPEED]],
      [:LUNALA,    :SHADOWSHIELD,    :TIMID,   :LEFTOVERS,    [:MOONGEISTBEAM, :MOONBLAST, :CALMMIND, :MOONLIGHT],    [:SPECIAL_ATTACK, :SPEED]],
      [:DARKRAI,   :BADDREAMS,       :TIMID,   :FOCUSSASH,    [:DARKVOID, :NASTYPLOT, :DARKPULSE, :SLUDGEBOMB],       [:SPECIAL_ATTACK, :SPEED]],
    ]
    def super_pokemon(row, trainer)
      species, ability, nature, item, moves, evs = row
      return nil unless GameData::Species.exists?(species)
      pkmn = Pokemon.new(species, GHOST_TRAINER_LEVEL, trainer)
      pkmn.ability = ability if GameData::Ability.exists?(ability)
      pkmn.nature  = nature
      pkmn.item    = item if GameData::Item.exists?(item)
      GameData::Stat.each_main { |st| pkmn.iv[st.id] = Pokemon::IV_STAT_LIMIT; pkmn.ev[st.id] = 0 }
      evs.each { |st| pkmn.ev[st] = Pokemon::EV_STAT_LIMIT }
      pkmn.ev[:DEFENSE] = 4
      known = moves.select { |m| GameData::Move.exists?(m) }
      unless known.empty?
        pkmn.forget_all_moves
        known.each { |m| pkmn.learn_move(m) }
      end
      pkmn.calc_stats
      pkmn
    end

    # his normal team, tuned too: perfect IVs, 252 in its better attacking stat
    # and in Speed (bulky slow ones: in HP instead), 4 in HP or Defense, and a
    # nature that raises the stat it hits with or Speed and lowers the one it
    # doesn't use
    def tuned(pkmn)
      base = pkmn.species_data.base_stats
      physical = base[:ATTACK] > base[:SPECIAL_ATTACK]
      atk = physical ? :ATTACK : :SPECIAL_ATTACK
      fast = base[:SPEED] >= 70
      GameData::Stat.each_main { |st| pkmn.iv[st.id] = Pokemon::IV_STAT_LIMIT; pkmn.ev[st.id] = 0 }
      pkmn.ev[atk] = Pokemon::EV_STAT_LIMIT
      if fast
        pkmn.ev[:SPEED] = Pokemon::EV_STAT_LIMIT
        pkmn.ev[:HP]    = 4
        pkmn.nature = physical ? (base[:ATTACK] >= 110 ? :ADAMANT : :JOLLY) : (base[:SPECIAL_ATTACK] >= 110 ? :MODEST : :TIMID)
      else
        pkmn.ev[:HP]      = Pokemon::EV_STAT_LIMIT
        pkmn.ev[:DEFENSE] = 4
        pkmn.nature = physical ? :ADAMANT : :MODEST
      end
      pkmn.calc_stats
      pkmn
    end

    def make_super_trainer
      trainer = NPCTrainer.new(_INTL("Super Ghost"), GHOST_TRAINER_TYPE)
      trainer.party = SUPER_TEAM.map { |row| super_pokemon(row, trainer) }.compact
      trainer.lose_text = _INTL("...no... NO! ...fine. You win. This time.")
      trainer
    end

    def make_trainer
      trainer = NPCTrainer.new(GHOST_TRAINER_NAME, GHOST_TRAINER_TYPE)
      aces = GHOST_TRAINER_ACES.select { |s| GameData::Species.exists?(s) }
      team = team_pool.sample(GHOST_TRAINER_TEAM_SIZE)
      team << aces.sample unless aces.empty?
      trainer.party = team.map { |s| tuned(Pokemon.new(s, GHOST_TRAINER_LEVEL, trainer)) }
      trainer.lose_text = "..."
      trainer
    end

    def start_battle
      unless $player.party.compact.any? { |p| p.hp > 0 && !p.egg? }
        pbMessage(_INTL("Your Pokémon are too tired to fight!\nHeal them at a Pokémon Center first."))
        return
      end
      result = nil
      cb = NetworkClient.on(cfg[:engage]) { |d| result = d }
      NetworkClient.send_msg({ action: cfg[:found], map_id: $game_map.map_id })
      300.times { Graphics.update; Input.update; NetworkClient.update; break if result }
      NetworkClient.remove(cfg[:engage], cb)
      unless result
        pbMessage(_INTL("Couldn't reach the server. Try again in a moment."))
        return
      end
      unless result["ok"]
        if (mins = result["wait_min"].to_i) > 0
          @quiet_until = System.unscaled_uptime + mins * 60
          pbMessage(_INTL("{1} drifts right through you...\nCome back for a battle in {2} min.", name, mins))
        end
        return
      end
      return unless GameData::TrainerType.exists?(GHOST_TRAINER_TYPE)
      @engage = result          # the server's word on this battle (the Ghost Girl: mad)
      setBattleRule("single")
      team = result["super"] ? make_super_trainer : make_trainer
      team = make_trainer if team.party.empty?
      outcome = TrainerBattle.start_core(team)
      claim_reward if outcome == Battle::Outcome::WIN
    end

    # the server puts the prizes in the prize queue: claim them right away
    # (with no answer they stay there, for the prize claim NPC)
    def claim_reward
      result = nil
      cb = NetworkClient.on(cfg[:reward]) { |d| result = d }
      NetworkClient.send_msg({ action: cfg[:won] })
      300.times { Graphics.update; Input.update; NetworkClient.update; break if result }
      NetworkClient.remove(cfg[:reward], cb)
      return unless result && result["ok"]
      @quiet_until = System.unscaled_uptime + 60 * 60
      NetworkAuction.request_claim
      data = NetworkAuction.wait_claim(600)
      NetworkAuction._deliver_prizes(data["prizes"]) if data && data["success"]
    end
  end
end

#===============================================================================
# Him on the map: walks through everything (as the hunt's boss flies)
#===============================================================================
class GhostTrainerCharacter < ShadowLugiaCharacter
  def name; @ghost_name || "Ghost Guy (airborne)"; end

  def initialize(map, charset = GhostTrainer.charset, cfg = GHOST_TRAINER_CFG)
    @ghost_name = cfg[:char_name]
    super(map, cfg[:key], charset)
    self.move_speed = cfg[:move_speed] || GHOST_TRAINER_MOVE_SPEED
    @step_anime = false
    @opacity    = GHOST_TRAINER_OPACITY
  end
end

#===============================================================================
# Server messages and hooks
#===============================================================================
NetworkClient.on("ghost_trainer_state") { |d| GhostTrainer.set_state(d) }
NetworkClient.on("ghost_watch") { |_d| GhostTrainer.toggle_watch unless GhostTrainer.carried? }
NetworkClient.on("ghost_carry") { |d| GhostTrainer.carry(d) }
NetworkClient.on("ghost_carry_drop") { |d| GhostTrainer.carry_drop(d) }

EventHandlers.add(:on_enter_map, :ghost_trainer, proc { |_old_map_id| GhostTrainer.destroy_sprite })

EventHandlers.add(:on_frame_update, :ghost_trainer, proc { GhostTrainer.watch_tick; GhostTrainer.tick })

# while watching him the player doesn't walk or talk to anything
module GhostTrainerWatchPlayer
  def ghost_watching?
    GhostTrainer.watching? || (defined?(GhostGirl) && GhostGirl.watching?)
  end

  def update_command_new
    return if ghost_watching?
    super
  end

  def update_event_triggering
    if ghost_watching?
      $game_temp.interact_calling = false
      return
    end
    super
  end
end
Game_Player.prepend(GhostTrainerWatchPlayer)

#===============================================================================
# Options > Ghost Battles (on by default): Off lets you walk through the Ghost
# Guy and the Ghost Girl without a battle (tag and carry games still work)
#===============================================================================
class PokemonSystem
  attr_writer :ghost_battles
  def ghost_battles; @ghost_battles ||= 0; end   # 0 = on, 1 = off
end

MenuHandlers.add(:options_menu, :ghost_battles, {
  "name"        => _INTL("Ghost Battles"),
  "order"       => 68,
  "type"        => EnumOption,
  "parameters"  => [_INTL("On"), _INTL("Off")],
  "description" => _INTL("Off: touching the Ghost Guy or Ghost Girl doesn't start a battle."),
  "get_proc"    => proc { next $PokemonSystem.ghost_battles },
  "set_proc"    => proc { |value, _scene| $PokemonSystem.ghost_battles = value }
})
