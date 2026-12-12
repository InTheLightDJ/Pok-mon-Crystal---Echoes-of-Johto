#===============================================================================
# Bounty Hunter Radio (Pokégear radio 14.5)
#
# Sheriff Dusty reads the Most Wanted (server: outlaw_board, the same list as
# the Wanted menu), then, if hunters are after YOU, where they were last seen
# (OutlawHunters.radio_lines: client-side, from your own hunters' trails).
#===============================================================================
module BountyRadio
  CHANNEL = 14.5
  REFRESH = 15
  SHOWN   = 5
  BGM = {
    :quiet  => "GSC 108 Pokégear Radio - Pokémon Channel",
    :wanted => "GSC 014 Hurry Along 2",
    :chased => "GSC 033 Battle! Team Rocket"
  }
  TIPS = [
    "Walk up to a wanted trainer and press the action button to bring them in. You keep 10% of the bounty!",
    "Got a bounty? Paying your fine at the Wanted menu wipes the slate clean.",
    "Hunters can't see through walls, signs or tall grass. Just saying.",
    "Champions check every house in town before they move on. Hiding indoors is a gamble.",
    "Officer Jenny never leaves her town. Outrun her and she'll give up.",
    "Coming quietly gets you half the jail time. Just saying, partner.",
    "JACK101 took up bounty hunting. Over $10,000 and near him, he's on you. Over $50,000, he'll come find you.",
    "Shops won't sell to anyone with a bounty. Stock up before you go bad, partner.",
    "There's one spooky place no bounty hunter will ever set foot. Find it and you can breathe easy."
  ]

  @rows  = nil
  @asked = nil

  class << self
    def online?
      defined?(NetworkAuth) && NetworkAuth.logged_in? && defined?(NetworkClient)
    end

    def set(d)
      @rows = d["rows"] if d.is_a?(Hash) && d["rows"].is_a?(Array)
    end

    def ask
      return unless online?
      return if @asked && System.uptime - @asked < REFRESH
      @asked = System.uptime
      NetworkClient.send_msg({ action: "outlaw_board" })
    end

    def chased?
      defined?(OutlawHunters) && OutlawHunters.hunters.any?(&:chasing?)
    end

    def bgm
      return BGM[:chased] if chased?
      @rows && !@rows.empty? ? BGM[:wanted] : BGM[:quiet]
    end

    def wanted_lines
      return [_INTL("Dusty : Hold your horses, the wanted posters are still coming off the press...")] if @rows.nil?
      return [_INTL("Dusty : Nobody's worth a plug nickel today. The streets are quiet. Too quiet.")] if @rows.empty?
      out = [_INTL("Dusty : Here's who's worth a pretty penny right now:")]
      @rows.first(SHOWN).each_with_index do |r, i|
        money = r["bounty"].to_i.to_s_formatted
        where = r["online"] ? _INTL("Out there right now!") : _INTL("Lying low.")
        out << _INTL("{1}. {2}, ${3}. {4}", i + 1, r["name"].to_s, money, where)
      end
      out
    end

    def lines
      ask
      return [_INTL("Dusty : ...static. Connect to the server, partner, and I'll read you the wanted list.")] unless online?
      out = wanted_lines
      hunters = defined?(OutlawHunters) ? OutlawHunters.radio_lines : []
      unless hunters.empty?
        out << _INTL("Dusty : And for you outlaws listening in, here's the word on the street:")
        out.concat(hunters.map { |l| "Dusty : " + l })
      end
      out << "Dusty : " + _INTL(TIPS.sample)
      out
    end
  end
end

NetworkClient.on("outlaw_board") { |d| BountyRadio.set(d) }

RadioHandlers.add(:radio_show, :bounty_radio, {
  "name"      => _INTL("Bounty Hunter Radio"),
  "channel"   => BountyRadio::CHANNEL,
  "bgm"       => proc { BountyRadio.bgm },
  "condition" => proc { true },
  "show"      => proc { |window|
    intro = [_INTL("Dusty : BOUNTY HUNTER RADIO! Who's wanted, and who's hunting 'em!")]
    next pbGetRadioFormatLine(window, BountyRadio.lines, intro)
  }
})
