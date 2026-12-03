#===============================================================================
# Blood Rayquaza vs Blood Deoxys: while both are on your map, an HP bar over
# each (BloodBossHpBar, 009_BloodLugia.rb), as the other boss fights have.
# Each blow (server blood_titans.js: blood_ray_hit { map_id, target, hp,
# max_hp, ray_hp, ray_max }) updates both and flashes Deoxys.
#===============================================================================
module BloodRayDeoxysBars
  @bars = {}

  def self.char_of(obj);   obj.instance_variable_get(:@char);   end
  def self.sprite_of(obj); obj.instance_variable_get(:@sprite); end

  # both here, both drawn: [ray char, ray sprite, deoxys char, deoxys sprite] or nil
  def self.pair
    return nil unless defined?(BloodRayquaza) && defined?(BloodDeoxys) && $game_map
    return nil unless BloodRayquaza.here? && BloodDeoxys.active? && BloodDeoxys.state &&
                      BloodDeoxys.state[:map_id] == $game_map.map_id
    rc, rs = char_of(BloodRayquaza), sprite_of(BloodRayquaza)
    dc, ds = char_of(BloodDeoxys), sprite_of(BloodDeoxys)
    return nil unless rc && rs && dc && ds && !rs.disposed? && !ds.disposed?
    return nil unless rc.map == $game_map && dc.map == $game_map
    [rc, rs, dc, ds]
  end

  def self.tick
    p = pair
    return dispose unless p
    vp = Spriteset_Map.viewport
    return unless vp
    rc, rs, dc, ds = p
    rst, dst = BloodRayquaza.state, BloodDeoxys.state
    @bars[:ray] ||= BloodBossHpBar.new(vp)
    @bars[:ray].update(rs, rc, rst[:hp].to_f / [rst[:max_hp], 1].max)
    @bars[:deoxys] ||= BloodBossHpBar.new(vp)
    @bars[:deoxys].update(ds, dc, dst[:hp].to_f / [dst[:max_hp], 1].max)
  rescue StandardError => e
    echoln("[RayDeoxysBars] #{e.message}") if $DEBUG
  end

  def self.dispose
    @bars.each_value { |b| b.dispose unless b.disposed? }
    @bars.clear
  end

  def self.hit(d)
    return unless $game_map && d["map_id"].to_i == $game_map.map_id
    if defined?(BloodDeoxys) && BloodDeoxys.state
      BloodDeoxys.state[:hp] = d["hp"].to_i
      BloodDeoxys.state[:max_hp] = [d["max_hp"].to_i, 1].max
    end
    if defined?(BloodRayquaza) && BloodRayquaza.state
      BloodRayquaza.state[:hp] = d["ray_hp"].to_i
      BloodRayquaza.state[:max_hp] = [d["ray_max"].to_i, 1].max
    end
    s = defined?(BloodDeoxys) ? sprite_of(BloodDeoxys) : nil
    s.flash(Color.new(255, 40, 40, 220), 12) if s && !s.disposed?
    pbSEPlay(BLOOD_DUEL_HIT_SE, 60) if pair && FileTest.audio_exist?("Audio/SE/#{BLOOD_DUEL_HIT_SE}")
  rescue StandardError => e
    echoln("[RayDeoxysBars] #{e.message}") if $DEBUG
  end
end

NetworkClient.on("blood_ray_hit") { |d| BloodRayDeoxysBars.hit(d) }
EventHandlers.add(:on_frame_update, :blood_ray_deoxys_bars, proc { BloodRayDeoxysBars.tick })
EventHandlers.add(:on_enter_map, :blood_ray_deoxys_bars, proc { |_old| BloodRayDeoxysBars.dispose })
