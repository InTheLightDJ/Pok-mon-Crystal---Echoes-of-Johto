#===============================================================================
# Blood Entei and Blood Raikou (server: handlers/blood_entei.js, blood_raikou.js,
# both made by blood_suicune.js make()). Blood Suicune's brothers: BloodDogs
# (008_BloodSuicune.rb) in the same caves, seen with 16 badges, gone when you
# come near (no clubs for them).
#
#   Blood Entei:  only Fire-type moves hurt him, and only while he's asleep
#   Blood Raikou: only Electric-type moves hurt him, and only while he's poisoned
# A tenth of their HP a hit, shared by everyone. Blood Balls only; back a week
# after they're beaten or caught.
#
# They hunt: Entei goes after Blood Ho-Oh, Raikou after Blood Celebi (the server
# puts them on the prey's map; their blows shake the screen: blood_feud_hit).
#
# The three dogs clash when they meet (server: blood_dogs.js): every blow is a
# bolt of lightning on the one hit (blood_dogs_clash). Nobody wins.
#===============================================================================
BLOOD_ENTEI_SPECIES  = :BLOODENTEI
BLOOD_ENTEI_MOVES    = [:SACREDFIRE, :EXTREMESPEED, :CRUNCH, :STONEEDGE]
BLOOD_RAIKOU_SPECIES = :BLOODRAIKOU
BLOOD_RAIKOU_MOVES   = [:THUNDERBOLT, :SHADOWBALL, :EXTRASENSORY, :CALMMIND]

class Battle::BloodEnteiEncounter < Battle::BloodMewtwoEncounter
  def net; "blood_entei"; end
  def weaknesses; [:fire_asleep]; end
  def wounds_text(boss)
    return _INTL("Fire can't touch {1} while it's awake!", boss.pbThis) if boss.status != :SLEEP
    _INTL("{1}'s wounds close instantly! Only fire can hurt it now!", boss.pbThis)
  end
  def defeat_text(by); _INTL("{1} struck {2} down!", by, @boss_name); end
  def elsewhere_text; _INTL("{1} has been struck elsewhere too!", @boss_name); end
end

class Battle::BloodRaikouEncounter < Battle::BloodMewtwoEncounter
  def net; "blood_raikou"; end
  def weaknesses; [:electric_poisoned]; end
  def wounds_text(boss)
    return _INTL("Electricity can't reach {1} while it's healthy!", boss.pbThis) unless [:POISON].include?(boss.status)
    _INTL("{1}'s wounds close instantly! Only lightning can hurt it now!", boss.pbThis)
  end
  def defeat_text(by); _INTL("{1} struck {2} down!", by, @boss_name); end
  def elsewhere_text; _INTL("{1} has been struck elsewhere too!", @boss_name); end
end

# the weaknesses (see "Weaknesses" in 001_BloodMewtwo.rb):
#   :fire_asleep        a Fire-type move's hit while the boss is asleep (Blood Entei)
#   :electric_poisoned  an Electric-type move's hit while the boss is poisoned, or badly (Blood Raikou)
class Battle::BloodMewtwoEncounter
  alias _blood_dogs_weak_move? weak_move? unless method_defined?(:_blood_dogs_weak_move?)
  def weak_move?(move, user)
    boss = @battlers[1]
    if boss && (weak_to?(:fire_asleep) || weak_to?(:electric_poisoned))
      type = move.calcType || move.type
      return true if weak_to?(:fire_asleep) && boss.status == :SLEEP && type == :FIRE
      return true if weak_to?(:electric_poisoned) && boss.status == :POISON && type == :ELECTRIC
    end
    _blood_dogs_weak_move?(move, user)
  end
end

[BLOOD_ENTEI_SPECIES, BLOOD_RAIKOU_SPECIES].each { |sp| BLOOD_BOSS_SPECIES << sp unless BLOOD_BOSS_SPECIES.include?(sp) }

BloodEntei  = BloodDog.new("blood_entei", BLOOD_ENTEI_SPECIES, "Blood Entei", BLOOD_ENTEI_MOVES,
                           "Followers/BLOODENTEI", Battle::BloodEnteiEncounter)
BloodRaikou = BloodDog.new("blood_raikou", BLOOD_RAIKOU_SPECIES, "Blood Raikou", BLOOD_RAIKOU_MOVES,
                           "Followers/BLOODRAIKOU", Battle::BloodRaikouEncounter)

#===============================================================================
# The dogs' clash: a bolt of lightning on the one hit, a white flash, a shake
#===============================================================================
module BloodDogClash
  BOLT_LIFE = 0.45
  @bolts = []     # [sprite, born]

  class << self
    def dog(name)
      { "Blood Suicune" => BloodSuicune, "Blood Entei" => BloodEntei, "Blood Raikou" => BloodRaikou }[name.to_s]
    end

    def hit(d)
      return unless $game_map && d["map_id"].to_i == $game_map.map_id && $player && $player.badge_count >= BLOOD_SUICUNE_BADGES
      target = dog(d["target"])&.sprite
      $game_screen.start_flash(Color.new(255, 255, 220, d["first"] ? 230 : 170), d["first"] ? 14 : 8)
      $game_screen.start_shake(5, 9, d["first"] ? 16 : 10)
      se("Anim/Thunder9", 85)
      se("Anim/ThunderShock", 70) if d["first"]
      return unless target && !target.disposed?
      target.flash(Color.new(255, 240, 80, 230), 12)
      bolt(target.x, target.y - [target.oy / 2, 16].max)
    end

    def se(name, vol)
      pbSEPlay(name, vol) if FileTest.audio_exist?("Audio/SE/#{name}")
    end

    # a jagged bolt from the top of the screen down to (x, y)
    def bolt(x, y)
      vp = Spriteset_Map.viewport
      return unless vp && y > 8
      w = 96
      bmp = Bitmap.new(w, y.to_i)
      pts = [[w / 2, 0]]
      steps = [(y / 24).to_i, 3].max
      (1...steps).each { |i| pts << [w / 2 + rand(-28..28), (y * i / steps).to_i] }
      pts << [w / 2, y.to_i - 1]
      glow = Color.new(255, 230, 90, 160)
      core = Color.new(255, 255, 255, 255)
      pts.each_cons(2) do |(x0, y0), (x1, y1)|
        (y0..y1).each do |yy|
          t = y1 == y0 ? 0 : (yy - y0).to_f / (y1 - y0)
          xx = (x0 + (x1 - x0) * t).round
          bmp.fill_rect(xx - 3, yy, 7, 1, glow)
          bmp.fill_rect(xx - 1, yy, 3, 1, core)
        end
      end
      s = Sprite.new(vp)
      s.bitmap = bmp
      s.ox = w / 2
      s.x = x
      s.y = 0
      s.z = 999_999
      @bolts << [s, System.uptime]
    end

    def tick
      return if @bolts.empty?
      now = System.uptime
      @bolts.reject! do |s, born|
        t = (now - born) / BOLT_LIFE
        if t >= 1 || s.disposed?
          s.bitmap&.dispose unless s.disposed?
          s.dispose unless s.disposed?
          true
        else
          s.opacity = (255 * (1 - t)).to_i
          false
        end
      end
    end

    def clear
      @bolts.each { |s, _| s.bitmap&.dispose unless s.disposed?; s.dispose unless s.disposed? }
      @bolts.clear
    end
  end
end

NetworkClient.on("blood_dogs_clash") { |d| BloodDogClash.hit(d) }

EventHandlers.add(:on_enter_map, :blood_entei_raikou, proc { |_old_map_id|
  BloodEntei.destroy_sprite
  BloodRaikou.destroy_sprite
  BloodDogClash.clear
})
EventHandlers.add(:on_frame_update, :blood_entei_raikou, proc {
  BloodEntei.tick
  BloodRaikou.tick
  BloodDogClash.tick
})
