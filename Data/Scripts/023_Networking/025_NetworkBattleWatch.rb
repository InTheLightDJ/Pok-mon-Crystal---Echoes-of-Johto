#===============================================================================
# NetworkBattleWatch — read-only admin spectator view for a live PvP battle.
#
# Triggered by the server after a mod/admin runs `WatchBattle.Username` via the
# web/chat command bar (see ServerStuff/chat_server.js + handlers/battle.js
# registerSpectator). Works for duels and tournament matches.
#
# Two halves:
#   - The FIGHTERS' games: while someone watches (the server's battle_watched),
#     every line their battle shows, and every HP change / switch, goes to the
#     server as battle_watch_feed: the text plus what's on the field (species,
#     form, HP, status) in that game's own battler order. Read-only: nothing
#     comes back into the battle.
#   - The WATCHER's game: Scene_BattleWatch draws it like a battle screen
#     (both Pokémon, their HP bars, the message box), as one fighter's screen
#     shows it. Left/Right switches between the two fighters' screens (where
#     they disagree, that's a desync).
#
# The view opens once it's safe (overworld, no event running). It closes on B
# (admin_stop_watching), or after the battle ends (admin_battle_ended) on C.
# A fighter on an old version sends no feed: then the old once-a-round HP
# (admin_battle_update) still fills in.
#===============================================================================
module NetworkBattleWatch
  @pending  = nil   # snapshot waiting for a safe moment to open
  @active   = false
  @watched  = {}    # battle_id => true while a mod watches a battle we fight in
  @fighting = nil   # the battle this game is fighting now (Battle::NetworkPvP)

  class << self
    attr_accessor :fighting
  end

  def self.active?
    @active
  end

  def self.queue_snapshot(data)
    @pending = data
  end

  def self.watched?(battle_id)
    !battle_id.nil? && @watched[battle_id.to_s] == true
  end

  # the server: someone started / stopped watching our battle
  def self.set_watched(battle_id, on)
    return if battle_id.nil?
    if on
      @watched[battle_id.to_s] = true
      b = @fighting
      # what's out right now, so their screen isn't empty until the next line
      b.net_watch_feed(nil) if b && b.net_battle_id.to_s == battle_id.to_s
    else
      @watched.delete(battle_id.to_s)
    end
  rescue StandardError => e
    puts "[BattleWatch] #{e.message}"
  end

  # Called every frame; opens the view the moment it's safe to do so.
  def self.tick
    return if @active
    return unless @pending
    return unless $scene.is_a?(Scene_Map)
    return if $game_system.map_interpreter.running?
    snapshot = @pending
    @pending = nil
    _run(snapshot)
  end

  def self._run(snapshot)
    @active = true
    Scene_BattleWatch.new(snapshot).main
  ensure
    @active = false
  end
end

NetworkClient.on('admin_battle_snapshot') { |d| NetworkBattleWatch.queue_snapshot(d) }
NetworkClient.on('battle_watched')        { |d| NetworkBattleWatch.set_watched(d['battle_id'], d['on']) }

EventHandlers.add(:on_frame_update, :network_battle_watch_tick,
  proc { NetworkBattleWatch.tick if NetworkClient.connected? }
)

#===============================================================================
# The fighters' side: stream what this screen shows while it's being watched.
# (Battle::TourneyPvP inherits all of it.)
#===============================================================================
class Battle::NetworkPvP
  def net_battle_id
    @battle_id
  end

  # text: a line this screen just showed (nil: only the field changed);
  # ended: the battle is over on this screen
  def net_watch_feed(text = nil, ended = false)
    return unless NetworkBattleWatch.watched?(@battle_id)
    field = @battlers.map do |b|
      next nil unless b && b.pokemon
      { 'species' => b.species.to_s, 'form' => b.form.to_i, 'shiny' => (b.shiny? rescue false),
        'gender' => b.gender.to_i, 'name' => b.name.to_s, 'level' => b.level.to_i,
        'hp' => b.hp.to_i, 'totalhp' => b.totalhp.to_i, 'status' => b.status.to_s,
        'fainted' => (b.fainted? rescue b.hp <= 0) }
    end
    left = [0, 1].map do |idx|
      party = pbParty(idx) || []
      [party.count { |p| p && !p.egg? && !p.fainted? }, party.count { |p| p && !p.egg? }]
    end
    line = text.nil? ? nil : NetworkBattleLog._sanitize(text)[0, 200]
    line = nil if line && line.empty?
    NetworkClient.send_msg({ action: 'battle_watch_feed', battle_id: @battle_id,
                             text: line, field: field, left: left, ended: ended })
  rescue StandardError => e
    puts "[BattleWatch] feed: #{e.message}"
  end

  alias_method :_watch_orig_pbDisplay, :pbDisplay
  def pbDisplay(msg, &block)
    net_watch_feed(msg)
    _watch_orig_pbDisplay(msg, &block)
  end

  alias_method :_watch_orig_pbDisplayBrief, :pbDisplayBrief
  def pbDisplayBrief(msg)
    net_watch_feed(msg)
    _watch_orig_pbDisplayBrief(msg)
  end

  alias_method :_watch_orig_pbDisplayPaused, :pbDisplayPaused
  def pbDisplayPaused(msg, &block)
    net_watch_feed(msg)
    _watch_orig_pbDisplayPaused(msg, &block)
  end

  # a new Pokémon came out
  alias_method :_watch_orig_pbReplace, :pbReplace
  def pbReplace(idxBattler, idxParty, batonPass = false)
    _watch_orig_pbReplace(idxBattler, idxParty, batonPass)
    net_watch_feed(nil)
  end

  # after the round's HP sync (it can correct HP / faint a Pokémon)
  alias_method :_watch_orig_pbEORSwitch, :pbEORSwitch
  def pbEORSwitch(favorDraws = false)
    _watch_orig_pbEORSwitch(favorDraws)
    net_watch_feed(nil)
  end

  alias_method :_watch_orig_pbStartBattle, :pbStartBattle
  def pbStartBattle
    NetworkBattleWatch.fighting = self
    _watch_orig_pbStartBattle
  ensure
    net_watch_feed(nil, true)
    NetworkBattleWatch.fighting = nil if NetworkBattleWatch.fighting.equal?(self)
  end
end

class Battle::Battler
  alias_method :_watch_orig_pbReduceHP, :pbReduceHP
  def pbReduceHP(amt, anim = true, registerDamage = true, anyAnim = true)
    ret = _watch_orig_pbReduceHP(amt, anim, registerDamage, anyAnim)
    @battle.net_watch_feed(nil) if @battle.respond_to?(:net_watch_feed)
    ret
  end

  alias_method :_watch_orig_pbRecoverHP, :pbRecoverHP
  def pbRecoverHP(amt, anim = true, anyAnim = true)
    ret = _watch_orig_pbRecoverHP(amt, anim, anyAnim)
    @battle.net_watch_feed(nil) if @battle.respond_to?(:net_watch_feed)
    ret
  end
end

#===============================================================================
# Scene_BattleWatch — the watcher's battle screen.
#===============================================================================
class Scene_BattleWatch
  STATUS_ABBR = {
    'SLEEP'     => 'SLP', 'POISON' => 'PSN', 'BURN'  => 'BRN',
    'PARALYSIS' => 'PAR', 'FROZEN' => 'FRZ', 'FAINT' => 'FNT',
  }
  LINE_FRAMES      = 40   # how long a line stays before the next (a backlog goes faster)
  FAST_LINE_FRAMES = 10
  MSG_LINES        = 3

  def initialize(snapshot)
    @battle_id       = snapshot['battle_id']
    @names           = { 'c' => snapshot['challenger_name'] || '?', 'o' => snapshot['opponent_name'] || '?' }
    @ended           = false
    @view            = 'c'      # whose screen: the challenger's ('c') or the opponent's ('o')
    @st = {}
    %w[c o].each { |s| @st[s] = { field: nil, left: nil, lines: [], queue: [], wait: 0, shown: {}, feed: false } }
    # what the server already had (a watch started mid-battle)
    feed = snapshot['feed'] || {}
    %w[c o].each do |s|
      f = feed[s]
      next unless f.is_a?(Hash)
      @st[s][:field] = f['field'] if f['field']
      @st[s][:left]  = f['left']  if f['left']
      @st[s][:lines] = (f['lines'] || []).last(MSG_LINES)
      @st[s][:feed]  = true if f['field']
    end
    _round_update(snapshot['hp']) if snapshot['hp']
  end

  def main
    _create_ui
    @feed_cb = NetworkClient.on('admin_battle_feed') do |d|
      next unless d['battle_id'] == @battle_id
      s = @st[d['side']]
      next unless s
      s[:feed] = true
      s[:queue] << d
    end
    @update_cb = NetworkClient.on('admin_battle_update') do |d|
      _round_update(d['hp']) if d['battle_id'] == @battle_id
    end
    @ended_cb = NetworkClient.on('admin_battle_ended') { |_d| @ended = true }

    loop do
      Graphics.update
      Input.update
      NetworkClient.update
      %w[c o].each { |s| _tick(s) }
      _animate_hp
      _draw
      if Input.trigger?(Input::LEFT) || Input.trigger?(Input::RIGHT)
        @view = (@view == 'c') ? 'o' : 'c'
        pbPlayCursorSE rescue nil
      end
      if Input.trigger?(Input::BACK)
        NetworkClient.send_msg({ action: 'admin_stop_watching' }) unless @ended
        break
      end
      break if @ended && Input.trigger?(Input::USE)
    end
  ensure
    NetworkClient.remove('admin_battle_feed',   @feed_cb)   if @feed_cb
    NetworkClient.remove('admin_battle_update', @update_cb) if @update_cb
    NetworkClient.remove('admin_battle_ended',  @ended_cb)  if @ended_cb
    _dispose
  end

  private

  # the old once-a-round HP (challenger's battler order): only for a side
  # whose game sends no feed (an old version)
  def _round_update(hp)
    return unless hp.is_a?(Array)
    mirrored = hp.each_index.map { |i| hp[i ^ 1] }
    { 'c' => hp, 'o' => mirrored }.each do |s, list|
      next if @st[s][:feed]
      @st[s][:field] = list.map do |e|
        next nil unless e.is_a?(Hash)
        e.merge('fainted' => e['hp'].to_i <= 0)
      end
    end
  end

  # one side's feed, a line at a time (field-only updates go straight through)
  def _tick(side)
    s = @st[side]
    if s[:wait] > 0
      s[:wait] -= 1
      return
    end
    while (d = s[:queue].shift)
      s[:field] = d['field'] if d['field']
      s[:left]  = d['left']  if d['left']
      if d['text']
        s[:lines] << d['text']
        s[:lines].shift while s[:lines].length > MSG_LINES
        s[:wait] = s[:queue].length > 6 ? FAST_LINE_FRAMES : LINE_FRAMES
        break
      end
    end
  end

  # HP bars slide to the new value
  def _animate_hp
    %w[c o].each do |side|
      s = @st[side]
      next unless s[:field]
      s[:field].each_with_index do |e, i|
        next unless e
        target = e['hp'].to_i
        cur    = s[:shown][i] || target
        step   = [e['totalhp'].to_i / 40, 1].max
        cur = cur < target ? [cur + step, target].min : [cur - step, target].max if cur != target
        s[:shown][i] = cur
      end
    end
  end

  #-----------------------------------------------------------------------------
  def _create_ui
    sw = Settings::SCREEN_WIDTH
    sh = Settings::SCREEN_HEIGHT
    @vp = Viewport.new(0, 0, sw, sh)
    @vp.z = 100000
    @bg = Sprite.new(@vp)
    @bg.z = 0
    bg_file = "Graphics/Battlebacks/general_bg"
    if pbResolveBitmap(bg_file)
      @bg.bitmap = (Bitmap.new(bg_file) rescue nil)   # its own copy (disposed below)
    end
    unless @bg.bitmap
      @bg.bitmap = Bitmap.new(sw, sh)
      @bg.bitmap.fill_rect(0, 0, sw, sh, Color.new(150, 200, 150))
    end
    @foe = PokemonSprite.new(@vp)
    @foe.setOffset(PictureOrigin::BOTTOM)
    @foe.x = sw - 84
    @foe.y = 138
    @foe.z = 1
    @own = PokemonSprite.new(@vp)
    @own.setOffset(PictureOrigin::BOTTOM)
    @own.x = 84
    @own.y = sh - 74
    @own.z = 1
    @sprite_keys = { foe: nil, own: nil }
    @overlay = Sprite.new(@vp)
    @overlay.z = 2
    @overlay.bitmap = Bitmap.new(sw, sh)
  end

  def _dispose
    @overlay.bitmap.dispose
    @overlay.dispose
    @foe.dispose
    @own.dispose
    @bg.bitmap.dispose rescue nil
    @bg.dispose
    @vp.dispose
  end

  def _status_text(raw)
    return nil if raw.nil? || raw.empty? || raw == 'NONE'
    STATUS_ABBR[raw] || raw[0, 3]
  end

  def _hp_color(ratio)
    return Color.new(80, 220, 80)  if ratio > 0.5
    return Color.new(240, 210, 60) if ratio > 0.2
    Color.new(220, 70, 70)
  end

  def _set_sprite(sprite, key, e, back)
    if e.nil? || (e['fainted'] && e['hp'].to_i <= 0)
      sprite.visible = false
      return
    end
    sprite.visible = true
    k = [e['species'], e['form'], e['shiny'], e['gender'], back]
    return if @sprite_keys[key] == k
    @sprite_keys[key] = k
    sp = e['species'].to_s.to_sym
    if GameData::Species.exists?(sp)
      sprite.setSpeciesBitmap(sp, e['gender'].to_i, e['shiny'] ? true : false, back, e['form'].to_i)
    else
      sprite.clearBitmap
    end
  rescue StandardError => err
    puts "[BattleWatch] sprite: #{err.message}"
    sprite.clearBitmap rescue nil
  end

  def _draw_box(bmp, x, y, w, e, shown_hp, left)
    bmp.fill_rect(x - 1, y - 1, w + 2, 40, Color.new(40, 40, 40))
    bmp.fill_rect(x, y, w, 38, Color.new(248, 248, 232))
    return unless e
    name    = e['name'].to_s
    name    = e['species'].to_s.capitalize if name.empty?
    totalhp = [e['totalhp'].to_i, 1].max
    hp      = shown_hp || e['hp'].to_i
    ratio   = hp / totalhp.to_f
    bmp.font.size  = 13
    bmp.font.bold  = true
    bmp.font.color = Color.new(40, 40, 40)
    bmp.draw_text(x + 4, y + 1, w - 54, 15, name)
    bmp.font.bold  = false
    bmp.draw_text(x + w - 50, y + 1, 46, 15, "Lv#{e['level']}", 2)
    st = _status_text(e['status'])
    st = 'FNT' if e['fainted'] && e['hp'].to_i <= 0
    if st
      bmp.font.size  = 11
      bmp.font.color = Color.new(200, 80, 40)
      bmp.draw_text(x + 4, y + 16, 30, 12, st)
    end
    bar_x = x + 34
    bar_w = w - 40
    bmp.fill_rect(bar_x, y + 19, bar_w, 6, Color.new(60, 60, 60))
    bmp.fill_rect(bar_x, y + 19, (bar_w * [ratio, 0].max).round, 6, _hp_color(ratio))
    bmp.font.size  = 11
    bmp.font.color = Color.new(40, 40, 40)
    bmp.draw_text(bar_x, y + 25, bar_w, 12, "#{hp}/#{totalhp}", 2)
    # Pokémon left: a dot each
    if left.is_a?(Array)
      alive, total = left[0].to_i, left[1].to_i
      total.times do |i|
        c = i < alive ? Color.new(220, 60, 60) : Color.new(150, 150, 150)
        bmp.fill_rect(x + 4 + i * 6, y + 30, 4, 4, c)
      end
    end
  end

  # simple word wrap
  def _wrap(bmp, text, width)
    out = []
    line = ""
    text.to_s.split(" ").each do |word|
      try = line.empty? ? word : "#{line} #{word}"
      if bmp.text_size(try).width > width && !line.empty?
        out << line
        line = word
      else
        line = try
      end
    end
    out << line unless line.empty?
    out
  end

  def _draw
    sw  = Settings::SCREEN_WIDTH
    sh  = Settings::SCREEN_HEIGHT
    bmp = @overlay.bitmap
    bmp.clear
    s     = @st[@view]
    other = (@view == 'c') ? 'o' : 'c'
    field = s[:field] || []
    # this screen: its own Pokémon is battler 0 (back), the foe battler 1 (front)
    own_e = field[0]
    foe_e = field[1]
    _set_sprite(@own, :own, own_e, true)
    _set_sprite(@foe, :foe, foe_e, false)

    # header
    bmp.fill_rect(0, 0, sw, 16, Color.new(18, 18, 55, 220))
    bmp.font.size  = 12
    bmp.font.bold  = true
    bmp.font.color = Color.new(255, 215, 0)
    bmp.draw_text(4, 1, sw - 8, 14, "#{@names[@view]}'s screen")
    bmp.font.bold  = false
    bmp.font.color = Color.new(200, 200, 220)
    bmp.draw_text(4, 1, sw - 8, 14, "<- -> #{@names[other]}'s", 2)

    left = s[:left] || []
    _draw_box(bmp, 6, 22, 150, foe_e, s[:shown][1], left[1])
    _draw_box(bmp, sw - 156, sh - 120, 150, own_e, s[:shown][0], left[0])
    unless s[:field]
      bmp.font.size  = 12
      bmp.font.color = Color.new(255, 255, 255)
      bmp.draw_text(0, 100, sw, 16, "(waiting for the battle...)", 1)
    end

    # message box
    by = sh - 72
    bmp.fill_rect(0, by, sw, 72, Color.new(200, 180, 60))
    bmp.fill_rect(3, by + 3, sw - 6, 66, Color.new(18, 18, 55))
    bmp.font.size  = 13
    bmp.font.color = Color.new(255, 255, 255)
    rows = s[:lines].flat_map { |l| _wrap(bmp, l, sw - 18) }.last(3)
    rows.each_with_index { |r, i| bmp.draw_text(9, by + 6 + i * 17, sw - 18, 17, r) }
    bmp.font.size  = 10
    bmp.font.color = Color.new(170, 170, 170)
    footer = @ended ? "Battle over. C: close" : "B: stop watching"
    bmp.draw_text(6, sh - 14, sw - 12, 12, footer, 2)
  end
end
