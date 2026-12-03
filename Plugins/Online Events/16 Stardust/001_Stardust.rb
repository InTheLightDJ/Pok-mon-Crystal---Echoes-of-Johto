#===============================================================================
# Stardust (server: handlers/stardust.js)
#   Use it from the Bag: a menu of what to use it for
#     Sparkle Trail      SPARKLE_MIN minutes of twinkles behind your follower
#                        (or you) per Stardust; other players see it too
#     TCG Holo Upgrade   one of your TCG cards becomes a holo (a booster
#                        pack's roll for the tier); a holo already: rolls
#                        again and keeps the rarer of the two
#     Night Spawn        only at night: a star Pokémon comes down to battle
#   Money: Ghost Air and the Auction House take it before tokens (1 Stardust
#   for 3 tokens). This game tells the server how much it has (dust_count),
#   and takes it out of the Bag when the server says (dust_take)
#===============================================================================
module StardustUses
  SPARKLE_MIN   = 30
  REPORT_FRAMES = 120
  NIGHT_SPECIES = [[:CLEFAIRY, 30], [:CLEFFA, 20], [:STARYU, 20], [:LUNATONE, 12], [:SOLROCK, 6],
                   [:MINIOR, 6], [:STARMIE, 3], [:CLEFABLE, 2], [:SIGILYPH, 1]]

  @reported = nil
  @sparkles = {}       # username (or :me) => until (System.uptime)
  @twinkles = []       # [sprite, born]
  @resend   = 0
  @choice   = nil

  class << self
    def count; $bag ? $bag.quantity(:STARDUST) : 0; end

    #---------------------------------------------------------------------------
    # The server's side: how much there is, taking it
    #---------------------------------------------------------------------------
    def report
      return unless NetworkClient.connected? && NetworkAuth.logged_in?
      n = count
      return if n == @reported
      @reported = n
      NetworkClient.send_msg({ action: "dust_count", n: n })
    rescue StandardError
      nil
    end

    def take(d)
      n = [d["n"].to_i, count].min
      return if n <= 0
      $bag.remove(:STARDUST, n)
      @reported = nil
      report
      @notes ||= []
      @notes << _INTL("-{1} Stardust", n)
    end

    #---------------------------------------------------------------------------
    # The Bag's Use: the menu
    #---------------------------------------------------------------------------
    def menu
      cmds = [_INTL("Sparkle Trail"), _INTL("TCG Holo Upgrade"), _INTL("Night Spawn"), _INTL("Cancel")]
      c = pbMessage(_INTL("What do you want to use the Stardust for?"), cmds, cmds.length)
      case c
      when 0 then sparkle_from_bag
      when 1
        return 0 unless defined?(TCG) && TCG.respond_to?(:collection)
        @choice = :holo
        return 2
      when 2
        unless PBDayNight.isNight?
          pbMessage(_INTL("The Stardust only shimmers under the night sky... Try again after dark."))
          return 0
        end
        @choice = :night
        return 2
      end
      0
    end

    # in the Bag: how many, then the trail starts
    def sparkle_from_bag
      max = [count, 24].min
      n = max > 1 ? pbMessageChooseNumber(_INTL("Use how many? ({1} min each)", SPARKLE_MIN), ChooseNumberParams.new.tap { |p| p.setRange(1, max); p.setDefaultValue(1) }) : 1
      return 0 if n <= 0
      $bag.remove(:STARDUST, n)
      left = [(@sparkles[:me] || 0) - System.uptime, 0].max
      @sparkles[:me] = System.uptime + left + n * SPARKLE_MIN * 60
      tell_sparkle
      @reported = nil
      mins = ((@sparkles[:me] - System.uptime) / 60).round
      pbMessage(_INTL("Your Pokémon is sparkling! The trail lasts {1} minutes.", mins))
      0
    end

    # after the Bag closed
    def use_in_field
      c = @choice
      @choice = nil
      case c
      when :holo  then holo_upgrade
      when :night then night_spawn
      end
    end

    #---------------------------------------------------------------------------
    # TCG Holo Upgrade
    #---------------------------------------------------------------------------
    def holo_upgrade
      ids = TCG.collection.keys.select { |id| TCG.card_count(id) > 0 && TCG.holo_id(id, TCG::HOLO_TIERS.first[0]) }
      if ids.empty?
        pbMessage(_INTL("You don't have any cards that can be made holo."))
        return
      end
      ids = ids.sort_by { |id| [TCG.card_name(TCG.base_id(id)).to_s, TCG.holo?(id) ? 1 : 0] }
      names = ids.map do |id|
        tier = TCG.holo_tier(id)
        tier ? _INTL("{1} ({2} holo) x{3}", TCG.card_name(id), TCG.holo_name(tier), TCG.card_count(id))
             : _INTL("{1} x{2}", TCG.card_name(id), TCG.card_count(id))
      end
      c = pbMessage(_INTL("Sprinkle Stardust on which card?"), names + [_INTL("Cancel")], names.length + 1)
      return if c < 0 || c >= ids.length
      id = ids[c]
      return unless $bag.has?(:STARDUST)
      old = TCG.holo_tier(id)
      new_tier = TCG.roll_holo_tier
      order = TCG::HOLO_TIERS.map(&:first)
      tier = old && order.index(old) > order.index(new_tier) ? old : new_tier
      $bag.remove(:STARDUST)
      @reported = nil
      TCG.remove_card(id)
      TCG.add_card(TCG.holo_id(id, tier))
      if old && tier == old
        pbMessage(_INTL("The Stardust sparkled... but {1} stayed {2} holo.", TCG.card_name(id), TCG.holo_name(tier)))
      else
        pbMessage(_INTL("✨ {1} became a {2} holo!", TCG.card_name(id), TCG.holo_name(tier)))
      end
    end

    #---------------------------------------------------------------------------
    # Night Spawn
    #---------------------------------------------------------------------------
    def night_spawn
      return unless $bag.has?(:STARDUST)
      pool = NIGHT_SPECIES.select { |s, _| GameData::Species.exists?(s) }
      return if pool.empty?
      r = rand(pool.sum { |_, w| w })
      species = pool.find { |_, w| (r -= w) < 0 }&.first || pool.first[0]
      level = ($player.able_party.map(&:level).max || 10) - rand(3..6)
      level = level.clamp(2, 100)
      $bag.remove(:STARDUST)
      @reported = nil
      pbMessage(_INTL("You tossed the Stardust into the night sky...\\1"))
      $game_screen&.start_flash(Color.new(255, 255, 220, 200), 16)
      pbSEPlay("Mining reveal") if FileTest.audio_exist?("Audio/SE/Mining reveal")
      pbMessage(_INTL("A shooting star fell nearby!"))
      WildBattle.start(species, level)
    end

    #---------------------------------------------------------------------------
    # Sparkle trails: yours and other players'
    #---------------------------------------------------------------------------
    def tell_sparkle
      return unless NetworkClient.connected?
      ms = (((@sparkles[:me] || 0) - System.uptime) * 1000).to_i
      NetworkClient.send_msg({ action: "dust_sparkle", ms: [ms, 0].max })
    rescue StandardError
      nil
    end

    def peer(d)
      name = d["username"].to_s
      return if name.empty? || (NetworkAuth.username.to_s.casecmp?(name) rescue false)
      @sparkles[name] = System.uptime + d["ms"].to_i / 1000.0
    end

    # who's sparkling here: [character to sparkle behind, ...]
    def sparkling
      now = System.uptime
      out = []
      @sparkles.delete_if { |_, t| t <= now }
      @sparkles.each_key do |who|
        if who == :me
          f = (FollowingPkmn.get_event rescue nil) if defined?(FollowingPkmn)
          out << (f && !f.transparent ? f : $game_player)
        else
          peers = NetworkOverworld.instance_variable_get(:@peers) || {}
          key = peers.keys.find { |u| u.to_s.casecmp?(who.to_s) }
          next unless key
          out << (peers[key][":foll_obj"] || peers[key][":char_obj"])
        end
      end
      out.compact.select { |c| c.map == $game_map }
    rescue StandardError
      []
    end

    # rainbow twinkles: a 9x9 star with a dark edge so it shows on any ground
    TWINKLE_COLORS = [[255, 80, 80], [255, 160, 40], [255, 230, 50], [80, 230, 90],
                      [60, 200, 255], [110, 120, 255], [200, 90, 255], [255, 110, 200]]

    def twinkle_bitmap
      @twinkle_bms ||= TWINKLE_COLORS.map do |r, g, bl|
        b = Bitmap.new(9, 9)
        edge = Color.new(40, 20, 60, 200)
        col  = Color.new(r, g, bl)
        core = Color.new(255, 255, 255)
        b.fill_rect(3, 0, 3, 9, edge)
        b.fill_rect(0, 3, 9, 3, edge)
        b.fill_rect(4, 1, 1, 7, col)
        b.fill_rect(1, 4, 7, 1, col)
        b.fill_rect(3, 3, 3, 3, col)
        b.fill_rect(4, 4, 1, 1, core)
        b
      end
      @twinkle_bms.sample
    end

    def update
      unless $scene.is_a?(Scene_Map)
        @twinkles.each { |s, _| s.dispose }
        @twinkles.clear
        return
      end
      report if Graphics.frame_count % REPORT_FRAMES == 0
      if @sparkles[:me] && System.uptime >= @resend
        @resend = System.uptime + 60
        tell_sparkle
      end
      if @notes && !@notes.empty? && defined?(JackBubble)
        (@note_bubbles ||= []) << JackBubble.new($game_player, @notes.shift, 1.6)
      end
      @note_bubbles&.each(&:update)
      @note_bubbles&.reject!(&:disposed?)
      vp = Spriteset_Map.viewport
      if vp && Graphics.frame_count % 6 == 0
        sparkling.each do |c|
          s = Sprite.new(vp)
          s.bitmap = twinkle_bitmap
          s.ox = s.oy = 4
          s.x = c.screen_x + rand(-10..10)
          s.y = c.screen_y - rand(4..22)
          s.z = c.screen_z + 1
          @twinkles << [s, System.uptime]
        end
      end
      @twinkles.delete_if do |s, born|
        age = System.uptime - born
        if age > 0.9
          s.dispose
          true
        else
          s.opacity = (255 * (1 - age / 0.9)).to_i
          s.y -= 1 if Graphics.frame_count.even?
          false
        end
      end
    end
  end
end

ItemHandlers::UseFromBag.add(:STARDUST, proc { |_item| StardustUses.menu })
ItemHandlers::UseInField.add(:STARDUST, proc { |_item| StardustUses.use_in_field; false })   # (it takes its own Stardust)

NetworkClient.on("dust_take") { |d| StardustUses.take(d) }
NetworkClient.on("peer_sparkle") { |d| StardustUses.peer(d) }
EventHandlers.add(:on_frame_update, :stardust_uses, proc { StardustUses.update })
