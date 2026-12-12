#===============================================================================
# Field Throw: throw a Poké Ball at the wild Pokémon walking around the map
# (Visible Overworld Wild Encounters' Game_PokeEvent,
# Data/Scripts/022_Plugins/006_Overworld_encounters).
#
#   - Any Poké Ball can be registered in the Bag (Register), then thrown with
#     the register button (or picked from the Ready Menu, or "Throw" in the Bag).
#   - The ball flies straight ahead in the facing direction, up to RANGE tiles,
#     and stops at the first thing in the way.
#   - It hits a wild Pokémon: a capture attempt, with the same odds as the
#     first turn of a battle (the game's own catch formula and Poké Ball
#     effects). The Pokémon goes into the ball, it drops, it wobbles up to 3
#     times, then:
#       caught     it goes to the PC (the party only when every Box is full)
#       broke free it's angry: it runs straight at the player and a battle starts
#   - It hits nothing (or something that isn't a catchable spawn): the ball
#     breaks where it lands. It's used up, and there's no message.
#   - Online, everyone on the map sees the ball, and it also stops at other
#     players and their followers: with Steal on (both of you), hitting their
#     follower tries to steal it (Plugins/Online Events/24 Outlaws).
#   - Never: blood bosses (and Blood Ursaluna), the Scavenger Hunt's Shadow
#     Pokémon, roaming Pokémon, the server's roaming spawn. The ball bounces
#     off them and breaks. Ultra Beasts and the other bosses aren't overworld spawns.
#===============================================================================
module FieldThrow
  RANGE       = 6      # tiles
  ANGRY_SPEED = 5      # the angry Pokémon's move speed (player walks at 4)
  ANGRY_WAIT  = 5.0    # seconds: it starts the battle by then even if stuck
  BALL_SIZE   = 40     # one frame of Graphics/Battle animations/ball_X

  DIRS = { 2 => [0, 1], 4 => [-1, 0], 6 => [1, 0], 8 => [0, -1] }

  @angry = nil   # [event, map_id, since]

  module_function

  def ball?(item)
    data = GameData::Item.try_get(item)
    return data && data.is_poke_ball? ? true : false
  end

  #-----------------------------------------------------------------------------
  # The throw (returns true: the item was "used", so no "Can't use that" text)
  #-----------------------------------------------------------------------------
  def use(ball)
    return true if !$bag.has?(ball)
    if !can_throw?
      pbMessage(_INTL("There's no room to throw that here."))
      return true
    end
    if $PokemonStorage.full? && $player.party_full?
      pbMessage(_INTL("There's no room left in the PC or your party for another Pokémon!"))
      return true
    end
    $game_player.straighten
    target, tiles = aim
    $bag.remove(ball)
    sync = defined?(OutlawThrow)   # other players see the ball (Plugins/Online Events/24 Outlaws)
    begin
      if sync && target.is_a?(OutlawThrow::PeerTarget)
        OutlawThrow.throw_at_peer(ball, target, tiles)
      elsif !target
        OutlawThrow.share(ball, tiles, "miss") if sync
        fly(ball, nil, tiles)
        shatter
        OutlawThrow.missed if sync
      elsif !catchable?(target)
        OutlawThrow.share(ball, tiles, "bounce") if sync
        fly(ball, target, tiles)
        bounce(ball, target)
        shatter
      else
        throw_at(ball, target, tiles)
      end
    ensure
      dispose_sprite
    end
    return true
  end

  def can_throw?
    return false if !$scene.is_a?(Scene_Map) || !$game_player
    return false if pbInSafari? || pbInBugContest?
    return false if $game_temp.in_battle || $PokemonGlobal.battlingSpawnedPokemon
    return true
  end

  # [first event in the line of fire or nil, tiles flown]
  def aim
    dx, dy = DIRS[$game_player.direction] || [0, 1]
    x = $game_player.x
    y = $game_player.y
    RANGE.times do |i|
      x += dx
      y += dy
      return [nil, i] if !$game_map.valid?(x, y)
      ev = $game_map.events.values.find do |e|
        e.x == x && e.y == y && !e.through && e.character_name != "" &&
          e.opacity > 0 && !e.transparent
      end
      return [ev, i + 1] if ev
      # another player or their follower (Plugins/Online Events/24 Outlaws)
      peer = defined?(OutlawThrow) ? OutlawThrow.peer_at(x, y) : nil
      return [peer, i + 1] if peer
    end
    return [nil, RANGE]
  end

  def catchable?(ev)
    return false if !ev.is_a?(Game_PokeEvent) || !ev.pokemon.is_a?(Pokemon)
    pkmn = ev.pokemon
    return false if pkmn.respond_to?(:event_look) && pkmn.event_look == "SHADOW"
    sp = pkmn.species.to_s
    return false if sp.start_with?("BLOOD") || sp == "BLACKTOSE"
    return false if defined?(BLOOD_BOSS_SPECIES) && BLOOD_BOSS_SPECIES.include?(pkmn.species)
    if defined?(NetworkRoamSpawn) && NetworkRoamSpawn.respond_to?(:active?) &&
       NetworkRoamSpawn.active? && pkmn.species == NetworkRoamSpawn.species_id
      return false
    end
    # an ordinary roaming Pokémon's spawn sets $PokemonGlobal.roamEncounter
    roamer = (ev.list || []).any? { |cmd| cmd.code == 355 && cmd.parameters[0].to_s.include?("roamEncounter = [") }
    return !roamer
  end

  #-----------------------------------------------------------------------------
  # Catching
  #-----------------------------------------------------------------------------
  def throw_at(ball, ev, tiles)
    pkmn = ev.pokemon
    frozen = ev.instance_variable_get(:@move_type)
    ev.instance_variable_set(:@move_type, 0)   # holds still for the throw
    wait(0.05) while ev.moving? || ev.jumping?
    $player.pokedex.register(pkmn) rescue nil   # seen
    calc = FieldThrow::FakeBattle.new(pkmn)
    shakes = calc.pbCaptureCalc(pkmn, calc.foe, nil, ball)
    crit = calc.criticalCapture
    OutlawThrow.share(ball, tiles, shakes >= 4 ? "catch" : "broke", crit ? 1 : [shakes, 3].min) if defined?(OutlawThrow)
    fly(ball, ev, tiles)
    absorb(ball, ev)
    wobble(crit ? 1 : [shakes, 3].min)
    if shakes >= 4
      caught(ball, ev, pkmn, calc)
    else
      ev.instance_variable_set(:@move_type, frozen)
      broke_free(ball, ev, shakes)
    end
  end

  def caught(ball, ev, pkmn, calc)
    pbSEPlay("Battle catch click")
    fade_ball_tone
    $game_map.removeThisEventfromMap(ev.id) if $game_map.events[ev.id].equal?(ev)
    dispose_sprite
    pbMEPlay(pbGetWildCaptureME)
    pbMessage(_INTL("Gotcha! {1} was caught!", pkmn.name) + "\\wtnp[30]")
    Battle::PokeBallEffects.onCatch(ball, calc, pkmn) rescue nil
    pkmn.poke_ball = ball
    pkmn.makeUnmega if pkmn.mega?
    pkmn.makeUnprimal rescue nil
    pkmn.update_shadow_moves if pkmn.shadowPokemon?
    pkmn.record_first_moves
    pkmn.forced_form = nil if MultipleForms.hasFunction?(pkmn.species, "getForm")
    record(pkmn)
    store(pkmn)
    after_catch(pkmn)
  end

  def record(pkmn)
    dex = $player.pokedex
    dex.register_caught(pkmn.species) rescue nil
    return if $player.owned?(pkmn.species)
    dex.set_owned(pkmn.species)
    if defined?(NetworkAuth) && NetworkAuth.logged_in?
      NetworkClient.send_msg({ action: 'dex_sync', seen: dex.seen_count, caught: dex.owned_count }) rescue nil
      pbCheckDexCompletionAchievements rescue nil
    end
    return if !$player.has_pokedex || !dex.species_in_unlocked_dex?(pkmn.species)
    pbMessage(_INTL("{1}'s data was added to the Pokédex.", pkmn.name))
    dex.register_last_seen(pkmn)
    pbFadeOutIn do
      scene  = PokemonPokedexInfo_Scene.new
      screen = PokemonPokedexInfoScreen.new(scene)
      screen.pbDexEntry(pkmn.species)
    end
  end

  def store(pkmn)
    if !pkmn.shadowPokemon? && $PokemonSystem.givenicknames == 0 &&
       pbConfirmMessage(_INTL("Would you like to give a nickname to {1}?", pkmn.name))
      pkmn.name = pbEnterPokemonName(_INTL("{1}'s nickname?", pkmn.speciesName),
                                     0, Pokemon::MAX_NAME_SIZE, "", pkmn)
    end
    $game_temp.nuzlocke_party_size_before = $player.party.length if $game_temp.respond_to?(:nuzlocke_party_size_before=)
    box = $PokemonStorage.full? ? -1 : $PokemonStorage.pbStoreCaught(pkmn)
    if box >= 0
      pbMessage(_INTL("{1} has been sent to Box \"{2}\"!", pkmn.name, $PokemonStorage[box].name))
    else
      $player.party.push(pkmn)
      pbMessage(_INTL("The PC is full, so {1} has been added to your party.", pkmn.name))
    end
  end

  # what a battle's catch would set off (chains, Nuzlocke, Unown...)
  def after_catch(pkmn)
    if pkmn.species == :UNOWN && $PokemonGlobal.respond_to?(:unown_caught_forms)
      $PokemonGlobal.unown_caught_forms ||= []
      if !$PokemonGlobal.unown_caught_forms.include?(pkmn.form)
        $PokemonGlobal.unown_caught_forms << pkmn.form
        pbUpdateUnownSwitches rescue nil
      end
    end
    EventHandlers.trigger(:on_wild_battle_end, pkmn.species, pkmn.level, Battle::Outcome::CATCH)
  end

  #-----------------------------------------------------------------------------
  # It broke free: it charges at the player
  #-----------------------------------------------------------------------------
  def broke_free(ball, ev, shakes)
    @sprite_open = true
    set_ball_frame(0, true)
    pbSEPlay("Battle recall")
    appear(ev)
    dispose_sprite
    pkmn = ev.pokemon
    msg = [_INTL("Oh no! The Pokémon broke free!"), _INTL("Aww! It appeared to be caught!"),
           _INTL("Aargh! Almost had it!"), _INTL("Gah! It was so close, too!")][shakes] ||
          _INTL("Oh no! The Pokémon broke free!")
    pbMessage(msg)
    if !pbCheckBattleAllowedFor(ev)
      pbMessage(_INTL("{1} dove away under the water!", pkmn.name))
      $game_map.removeThisEventfromMap(ev.id)
      return
    end
    pkmn.play_cry rescue nil
    ev.animation_id = Settings::EXCLAMATION_ANIMATION_ID
    pbMessage(_INTL("{1} is angry!", pkmn.name))
    anger(ev)
  end

  # a water spawn can't be fought from the shore (same rule as touching it)
  def pbCheckBattleAllowedFor(ev)
    return true if $PokemonGlobal.surfing
    return true if VisibleEncounterSettings::BATTLE_WATER_FROM_SHORE
    return !$game_map.terrain_tag(ev.x, ev.y).can_surf
  end

  def anger(ev)
    ev.remaining_steps = 999 if ev.respond_to?(:remaining_steps=)
    ev.instance_variable_set(:@move_type, 2)   # toward the player
    ev.move_speed = ANGRY_SPEED
    ev.move_frequency = 6
    ev.through = false
    @angry = [ev, $game_map.map_id, System.uptime]
  end

  # each frame: it starts the battle once it reaches the player (or gives up
  # walking and lunges after ANGRY_WAIT)
  def update_angry
    return if !@angry
    ev, map_id, since = @angry
    if !$scene.is_a?(Scene_Map) || $game_map.map_id != map_id || !$game_map.events[ev.id].equal?(ev)
      @angry = nil
      return
    end
    return if $game_temp.in_battle || pbMapInterpreterRunning? || $game_temp.message_window_showing
    return if ev.starting
    near = (ev.x - $game_player.x).abs + (ev.y - $game_player.y).abs <= 1
    return if !near && System.uptime - since < ANGRY_WAIT
    return if ev.moving? || ev.jumping? || $game_player.moving?
    @angry = nil
    ev.turn_toward_player
    pbTurnTowardEvent($game_player, ev)
    ev.start
  end

  #-----------------------------------------------------------------------------
  # Animation (map screen coordinates, redrawn each frame)
  #-----------------------------------------------------------------------------
  def wait(seconds)
    t = System.uptime
    loop do
      Graphics.update
      Input.update
      pbUpdateSceneMap
      yield((System.uptime - t) / seconds) if block_given?
      break if System.uptime - t >= seconds
    end
  end

  def sprite(ball)
    return @sprite if @sprite && !@sprite.disposed?
    @viewport = Viewport.new(0, 0, Graphics.width, Graphics.height)
    @viewport.z = 99_998
    @ball = ball
    @sprite = Sprite.new(@viewport)
    @sprite.ox = BALL_SIZE / 2
    @sprite.oy = BALL_SIZE / 2
    @sprite_open = false
    set_ball_frame(0)
    return @sprite
  end

  def set_ball_frame(frame, open = @sprite_open)
    file = sprintf("Graphics/Battle animations/ball_%s%s", @ball, open ? "_open" : "")
    file = sprintf("Graphics/Battle animations/ball_POKEBALL%s", open ? "_open" : "") if !pbResolveBitmap(file)
    @bitmaps ||= {}
    @bitmaps[file] ||= Bitmap.new(file)
    bmp = @bitmaps[file]
    @sprite.bitmap = bmp
    size = bmp.height
    x = (bmp.width > size) ? frame * size : 0
    @sprite.src_rect.set(x, 0, size, size)
    @sprite.ox = size / 2
    @sprite.oy = size / 2
  end

  def dispose_sprite
    @sprite&.dispose
    @viewport&.dispose
    @bitmaps&.each_value { |b| b.dispose if !b.disposed? }
    @sprite = nil
    @viewport = nil
    @bitmaps = nil
  end

  # the middle of a character's tile on screen
  def center(c)
    return [c.screen_x, c.screen_y - 16]
  end

  # the ball's arc from the player to the target (or to the tile it lands on)
  def fly(ball, ev, tiles)
    s = sprite(ball)
    pbSEPlay("Battle throw")
    dx, dy = DIRS[$game_player.direction] || [0, 1]
    tiles = [tiles, 1].max
    dur = 0.18 + (0.06 * tiles)
    height = 14 + (tiles * 4)
    wait(dur) do |t|
      t = [t, 1.0].min
      sx, sy = center($game_player)
      if ev
        ex, ey = center(ev)
      else
        ex = sx + (dx * tiles * Game_Map::TILE_WIDTH)
        ey = sy + (dy * tiles * Game_Map::TILE_HEIGHT) + 10
      end
      s.x = sx + ((ex - sx) * t)
      s.y = sy + ((ey - sy) * t) - (Math.sin(t * Math::PI) * height)
      s.angle = -720 * t
      s.z = 1
    end
    s.angle = 0
    return if ev
    pbSEPlay("Battle ball drop")
    hop(s, s.x, s.y, 8, 0.2)
    wait(0.25)
  end

  def bounce(ball, ev)
    s = sprite(ball)
    pbSEPlay("Battle ball hit")
    dx, dy = DIRS[$game_player.direction] || [0, 1]
    x0 = s.x
    y0 = s.y
    wait(0.3) do |t|
      t = [t, 1.0].min
      s.x = x0 - (dx * 20 * t)
      s.y = y0 - (dy * 20 * t) - (Math.sin(t * Math::PI) * 16) + (12 * t)
    end
    pbSEPlay("Battle ball drop")
    wait(0.25)
  end

  # a miss: the ball breaks where it landed (it's gone, no message)
  def shatter
    s = @sprite
    return if !s
    pbSEPlay("Battle damage weak")
    @sprite_open = true
    set_ball_frame(0)
    x0 = s.x
    wait(0.3) do |t|
      t = [t, 1.0].min
      s.x = x0 + ((t * 10).to_i.even? ? 2 : -2)
      s.zoom_x = 1.0 + (0.5 * t)
      s.zoom_y = 1.0 - (0.6 * t)
      s.opacity = (255 * (1 - t)).round
    end
  end

  def hop(s, x, y, height, dur)
    wait(dur) do |t|
      t = [t, 1.0].min
      s.x = x
      s.y = y - (Math.sin(t * Math::PI) * height)
    end
  end

  # hit: the ball pops open, the Pokémon flashes and goes in, it drops
  def absorb(ball, ev)
    s = sprite(ball)
    pbSEPlay("Battle ball hit")
    x, y = center(ev)
    hop(s, x, y, 18, 0.2)
    y -= 18
    s.y = y
    @sprite_open = true
    set_ball_frame(0)
    pbSEPlay("Battle recall")
    char_sprite(ev)&.flash(Color.new(255, 255, 255, 255), 10)
    pbSEPlay("Battle jump to ball")
    wait(0.3) { |t| ev.opacity = (255 * (1 - [t, 1.0].min)).round }
    ev.opacity = 0
    @sprite_open = false
    set_ball_frame(0)
    wait(0.15)
    ground = center(ev)[1] + 10
    wait(0.2) { |t| s.y = y + ((ground - y) * [t, 1.0].min) }
    pbSEPlay("Battle ball drop")
    hop(s, x, ground, 6, 0.15)
    wait(0.35)
  end

  def wobble(times)
    times.times do
      pbSEPlay("Battle ball shake")
      set_ball_frame(1)
      wait(0.1)
      set_ball_frame(2)
      wait(0.2)
      set_ball_frame(0)
      wait(0.55)
    end
  end

  def fade_ball_tone
    return if !@sprite
    wait(0.25) { |t| v = -(110 * [t, 1.0].min); @sprite.tone.set(v, v, v) }
    wait(0.4)
  end

  def appear(ev)
    char_sprite(ev)&.flash(Color.new(255, 255, 255, 255), 10)
    wait(0.25) do |t|
      ev.opacity = (255 * [t, 1.0].min).round
      @sprite.opacity = 255 - ev.opacity if @sprite
    end
    ev.opacity = 255
  end

  def char_sprite(ev)
    sets = $scene.respond_to?(:spritesets) ? $scene.spritesets : nil
    set = sets && sets[$game_map.map_id]
    return nil if !set
    return set.character_sprites.find { |sp| sp.character.equal?(ev) }
  end

  #-----------------------------------------------------------------------------
  # A stand-in battle and battler for the game's catch formula and Poké Ball
  # effects (only what they ask about)
  #-----------------------------------------------------------------------------
  class FakeBattler
    attr_reader :pokemon

    def initialize(pkmn)
      @pokemon = pkmn
    end

    def index;         1;                                   end
    def species;       @pokemon.species;                     end
    def isSpecies?(s); @pokemon.isSpecies?(s);               end
    def level;         @pokemon.level;                       end
    def gender;        @pokemon.gender;                      end
    def form;          @pokemon.form;                        end
    def shiny?;        @pokemon.shiny?;                      end
    def hp;            @pokemon.hp;                          end
    def totalhp;       @pokemon.totalhp;                     end
    def status;        @pokemon.status;                      end
    def asleep?;       @pokemon.status == :SLEEP;            end
    def fainted?;      @pokemon.fainted?;                    end
    def pbHasType?(t); @pokemon.hasType?(t);                 end
    def pbWeight;      @pokemon.species_data.weight;         end
    def displaySpecies; @pokemon.species;                    end
    def displayGender;  @pokemon.gender;                     end
    def displayForm;    @pokemon.form;                       end
    def shadowPokemon?; @pokemon.shadowPokemon?;             end

    def airborne?
      return @pokemon.hasType?(:FLYING) || @pokemon.hasAbility?(:LEVITATE)
    end

    def method_missing(_name, *_args)
      return nil
    end

    def respond_to_missing?(_name, _private = false)
      return false
    end
  end

  class FakeBattle
    include Battle::CatchAndStoreMixin
    attr_reader :foe, :criticalCapture

    def initialize(pkmn)
      @foe = FakeBattler.new(pkmn)
      lead = $player.able_party[0] || $player.party[0]
      @ours = lead ? [FakeBattler.new(lead)] : []
      @criticalCapture = false
    end

    def pbPlayer;             $player;                        end
    def turnCount;            0;                              end
    def environment;          (pbGetEnvironment rescue :None); end
    def wildBattle?;          true;                           end
    def trainerBattle?;       false;                          end
    def opponent;             nil;                            end
    def allSameSideBattlers(_idx = 0); @ours;                 end
    def pbRandom(x);          rand(x);                        end
    def pbDisplay(msg);       pbMessage(msg);                 end
    def pbDisplayPaused(msg); pbMessage(msg);                 end
    def pbDisplayBrief(msg);  pbMessage(msg);                 end

    def time
      return 2 if $game_map.metadata&.battle_environment == :Cave
      now = pbGetTimeNow
      return 2 if PBDayNight.isNight?(now)
      return 1 if PBDayNight.isEvening?(now)
      return 0
    end

    def method_missing(_name, *_args)
      return nil
    end

    def respond_to_missing?(_name, _private = false)
      return false
    end
  end
end

#===============================================================================
# Poké Balls can be registered, and used from the field
#===============================================================================
ItemHandlers::UseInField.addIf(:field_throw,
  proc { |item| FieldThrow.ball?(item) },
  proc { |item| next FieldThrow.use(item) }
)

ItemHandlers::UseText.addIf(:field_throw,
  proc { |item| FieldThrow.ball?(item) },
  proc { |_item| next _INTL("Throw") }
)

# The register button: a registered Poké Ball is the quick throw (the button
# otherwise only tries the first registered item). Other registered items stay
# in the Ready Menu. Registered items with no field use (left over from older
# versions) are dropped, so they can't block the button.
alias field_throw_pbUseKeyItem pbUseKeyItem
def pbUseKeyItem
  reg = $bag.registered_items
  reg.reject! { |i| !GameData::Item.exists?(i) || !ItemHandlers.hasUseInFieldHandler(i) }
  balls = reg.select { |i| FieldThrow.ball?(i) }
  if balls.any?
    ball = balls.find { |i| $bag.has?(i) }
    if ball
      FieldThrow.use(ball)
    else
      pbMessage(_INTL("You don't have any {1} left!", GameData::Item.get(balls[0]).portion_name_plural))
    end
    return
  end
  field_throw_pbUseKeyItem
end

# one registered ball at a time: registering another swaps it
class PokemonBag
  alias field_throw_register register
  def register(item)
    if FieldThrow.ball?(item)
      @registered_items.reject! { |i| i != item && FieldThrow.ball?(i) }
    end
    field_throw_register(item)
  end
end

# from the Ready Menu / Pause Menu Bag
alias field_throw_pbUseKeyItemInField pbUseKeyItemInField
def pbUseKeyItemInField(item)
  return FieldThrow.use(item) if FieldThrow.ball?(item)
  return field_throw_pbUseKeyItemInField(item)
end

# "Throw" in the Bag closes the Bag, then the ball's thrown on the map
alias field_throw_pbUseItem pbUseItem
def pbUseItem(bag, item, bagscene = nil)
  return 2 if FieldThrow.ball?(item) && $scene.is_a?(Scene_Map)
  return field_throw_pbUseItem(bag, item, bagscene)
end

EventHandlers.add(:on_frame_update, :field_throw_angry,
  proc { FieldThrow.update_angry }
)
