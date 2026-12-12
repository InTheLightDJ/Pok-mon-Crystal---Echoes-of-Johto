#===============================================================================
# Hunter & thief skins, and the Wanted poster
#
# The server counts (handlers/outlaw.js, sent in outlaw_state):
#   claims - bounties you brought in (you won the bounty battle)
#   steals - other trainers' Pokémon you stole (each one taken)
# Reaching a count unlocks that wardrobe character (by trainer type, so the
# metadata ids don't matter). Checked whenever the state comes in, so a skin
# missed offline is given at the next login.
#
# Wanted poster (a Pokémon Center board event): script  pbWantedPoster
# Shows the top 3 bounties (online or not), and how many you've brought in.
#===============================================================================
module OutlawRanks
  # [count, trainer type]
  HUNTER_SKINS = [
    [5,   :POKEMONTRAINER_308],
    [10,  :POKEMONTRAINER_315],
    [25,  :POKEMONTRAINER_317],
    [50,  :POKEMONTRAINER_328],
    [100, :POKEMONTRAINER_331],   # Bounty Hunter Steven
    [200, :POKEMONTRAINER_332],
    [300, :POKEMONTRAINER_334]    # Bounty Hunter Wallace
  ]
  THIEF_SKINS = [
    [5,   :POKEMONTRAINER_307],
    [10,  :POKEMONTRAINER_316],
    [25,  :POKEMONTRAINER_318],
    [50,  :POKEMONTRAINER_333],
    [100, :POKEMONTRAINER_327],
    [200, :POKEMONTRAINER_319]
  ]

  module_function

  def player_id(trainer_type)
    GameData::PlayerMetadata.each { |m| return m.id if m.trainer_type == trainer_type }
    nil
  end

  def skin_name(trainer_type)
    GameData::TrainerType.exists?(trainer_type) ? GameData::TrainerType.get(trainer_type).name : trainer_type.to_s
  end

  def claims; ((Outlaw.state && Outlaw.state["claims"]) || 0).to_i; end
  def steals; ((Outlaw.state && Outlaw.state["steals"]) || 0).to_i; end

  # the next one still to earn: [count, trainer type] or nil
  def next_skin(list, have)
    list.find { |n, _| have < n }
  end

  # unlock everything the counts have reached; a note for each new one
  def check
    return unless $PokemonGlobal && Outlaw.state
    [[HUNTER_SKINS, claims, :hunter], [THIEF_SKINS, steals, :thief]].each do |list, have, kind|
      list.each do |n, tt|
        next if have < n
        id = player_id(tt) or next
        next if PlayerUnlocks.unlocked?(id)
        PlayerUnlocks.unlock(id)
        if kind == :hunter
          Outlaw.note(_INTL("✨ {1} bounties brought in! {2} joined your wardrobe!", n, skin_name(tt)))
        else
          Outlaw.note(_INTL("✨ {1} Pokémon stolen! {2} joined your wardrobe!", n, skin_name(tt)))
        end
      end
    end
  rescue StandardError => e
    echoln("[OutlawRanks] #{e.message}") if $DEBUG
  end
end

module Outlaw
  class << self
    alias _ranks_got_state got_state unless method_defined?(:_ranks_got_state)
    def got_state(d)
      _ranks_got_state(d)
      OutlawRanks.check
    end
  end
end

#===============================================================================
# The poster
#===============================================================================
class WantedPoster
  PAPER  = Color.new(222, 196, 140)
  PAPER2 = Color.new(196, 164, 104)
  INK    = Color.new(64, 36, 20)
  RED    = Color.new(168, 32, 24)
  FAINT  = Color.new(120, 90, 60)
  NONE   = Color.new(0, 0, 0, 0)

  def initialize(rows)
    @rows = rows
  end

  def main
    @vp = Viewport.new(0, 0, Graphics.width, Graphics.height)
    @vp.z = 200_000
    @sprite = BitmapSprite.new(Graphics.width, Graphics.height, @vp)
    draw
    loop do
      Graphics.update
      Input.update
      break if Input.trigger?(Input::BACK) || Input.trigger?(Input::USE)
    end
    pbPlayDecisionSE
  ensure
    @sprite&.dispose
    @vp&.dispose
  end

  def fit(b, text, max_w)
    return text if b.text_size(text).width <= max_w
    t = text.dup
    t = t[0...-1] while t.length > 1 && b.text_size("#{t}...").width > max_w
    "#{t}..."
  end

  # split text into lines that fit max_w (by words; by characters when the
  # text has no spaces, e.g. Japanese)
  def wrap(b, text, max_w)
    spaced = text.include?(" ")
    tokens = spaced ? text.split(" ") : text.chars
    joiner = spaced ? " " : ""
    lines = []
    cur = ""
    tokens.each do |tok|
      t = cur.empty? ? tok : "#{cur}#{joiner}#{tok}"
      if cur.empty? || b.text_size(t).width <= max_w
        cur = t
      else
        lines << cur
        cur = tok
      end
    end
    lines << cur unless cur.empty?
    lines.map { |l| fit(b, l, max_w) }
  end

  def draw
    b = @sprite.bitmap
    w = Graphics.width
    h = Graphics.height
    b.clear
    b.fill_rect(0, 0, w, h, Color.new(40, 28, 18))
    b.fill_rect(4, 4, w - 8, h - 8, PAPER2)
    b.fill_rect(7, 7, w - 14, h - 14, PAPER)
    pbSetSystemFont(b)
    pbDrawTextPositions(b, [[_INTL("WANTED"), w / 2, 10, :center, RED, NONE]])
    b.fill_rect(20, 40, w - 40, 2, INK)
    pbSetSmallFont(b)
    lh = [b.text_size("Ag").height, 14].max + 2   # one line of small text
    left  = 16
    right = w - 16
    inner = right - left - 12
    texts = []
    y = 48
    if @rows.empty?
      wrap(b, _INTL("Nobody's wanted right now."), inner).each do |l|
        texts << [l, w / 2, y + 10, :center, INK, NONE]
        y += lh
      end
      wrap(b, _INTL("The streets are safe... for now."), inner).each do |l|
        texts << [l, w / 2, y + 10, :center, FAINT, NONE]
        y += lh
      end
      y += 20
    else
      row_h = (lh * 2) + 4
      @rows.first(3).each_with_index do |r, i|
        b.fill_rect(left, y, right - left, row_h, PAPER2)
        b.fill_rect(left + 2, y + 2, right - left - 4, row_h - 4, PAPER)
        cash = "$#{r['bounty'].to_i.to_s_formatted}"
        cash_w = b.text_size(cash).width
        name = "#{i + 1}. #{r['name']}"
        texts << [fit(b, name, inner - cash_w - 10), left + 6, y + 4, :left, INK, NONE]
        texts << [cash, right - 6, y + 4, :right, RED, NONE]
        status = r["online"] ? _INTL("On the loose") : _INTL("In hiding")
        texts << [fit(b, status, (inner / 2) - 4), left + 6, y + 4 + lh, :left, r["online"] ? RED : FAINT, NONE]
        texts << [fit(b, _INTL("REWARD"), (inner / 2) - 4), right - 6, y + 4 + lh, :right, FAINT, NONE]
        y += row_h + 2
      end
    end
    # bottom notes, wrapped, kept inside the paper
    have = OutlawRanks.claims
    nxt = OutlawRanks.next_skin(OutlawRanks::HUNTER_SKINS, have)
    line = if nxt
             _INTL("You've brought in {1}. Next reward at {2}.", have, nxt[0])
           else
             _INTL("You've brought in {1}. A true legend!", have)
           end
    notes = wrap(b, _INTL("Walk up to them and press the action button!"), right - left).map { |l| [l, INK] } +
            wrap(b, line, right - left).map { |l| [l, FAINT] }
    ny = [y + 2, h - 10 - (notes.length * lh)].max
    notes.each do |l, col|
      break if ny + lh > h - 8
      texts << [l, w / 2, ny, :center, col, NONE]
      ny += lh
    end
    pbDrawTextPositions(b, texts)
  end
end

def pbWantedPoster
  online = (NetworkClient.connected? rescue false) && (NetworkAuth.logged_in? rescue false)
  unless online
    pbMessage(_INTL("The poster is too faded to read... (Connect to the server to see who's wanted.)"))
    return
  end
  d = Outlaw.ask({ action: "outlaw_board" }, "outlaw_board")
  unless d
    pbMessage(_INTL("The poster is too faded to read... (Couldn't reach the server.)"))
    return
  end
  pbFadeOutIn { WantedPoster.new(d["rows"] || []).main }
end
