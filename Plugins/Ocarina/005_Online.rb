#===============================================================================
# Ocarina - shared songs (ServerStuff handlers/ocarina.js)
# A song can be shared to the server from the Songs menu; everyone can list
# the shared songs and listen to them (the LISTEN screen plays it and shows
# each note's holes and tab as it goes). Each request carries a req id and
# waits a moment for the answer with the same id.
#===============================================================================
module Ocarina
  module Online
    WAIT = 300       # frames to wait for the server (5 s)

    @replies = {}

    class << self
      def online?
        defined?(NetworkAuth) && NetworkAuth.logged_in? && NetworkClient.connected?
      rescue StandardError
        false
      end

      def me = (NetworkAuth.username.to_s rescue "")

      def got(d)
        @replies[d["req"].to_s] = d if d.is_a?(Hash) && d["req"]
      end

      # sends msg and waits for the answer: the reply hash, or nil (offline / no answer)
      def ask(msg)
        return nil unless online?
        req = "#{Time.now.to_i.to_s(36)}#{rand(36**5).to_s(36)}"
        NetworkClient.send_msg(msg.merge(req: req))
        WAIT.times do
          Graphics.update
          Input.update
          NetworkClient.update
          return @replies.delete(req) if @replies.key?(req)
        end
        nil
      rescue StandardError => e
        echoln("[Ocarina] #{e.message}") if $DEBUG
        nil
      end

      # => [true/false, message]
      def share(name, notes)
        d = ask({ action: "ocarina_share", name: name, notes: notes.map { |n| Ocarina.token(n) }.join(" ") })
        return [false, _INTL("The server didn't answer. Are you online?")] unless d
        return [false, d["reason"].to_s] if d["event"] == "ocarina_share_fail"
        [true, d["replaced"] ? _INTL("Your shared {1} is updated.", d["name"]) : _INTL("Shared {1}! Everyone can listen to it now.", d["name"])]
      end

      # => [{ id:, name:, owner:, count:, secs:, plays: }...] newest first, or nil
      def list
        d = ask({ action: "ocarina_list" })
        return nil unless d && d["songs"].is_a?(Array)
        d["songs"].map do |id, name, owner, count, secs, plays, _at|
          { id: id.to_i, name: name.to_s, owner: owner.to_s, count: count.to_i, secs: secs.to_i, plays: plays.to_i }
        end
      end

      # => { id:, name:, owner:, notes: [Note...] }, :missing, or nil (no answer)
      def get(id)
        d = ask({ action: "ocarina_get", id: id })
        return nil unless d
        return :missing if d["missing"]
        notes = d["notes"].to_s.split(" ").filter_map { |t| Ocarina.parse_token(t) }
        { id: id, name: d["name"].to_s, owner: d["owner"].to_s, notes: notes }
      end

      # => [true/false, message]
      def unshare(id)
        d = ask({ action: "ocarina_unshare", id: id })
        return [false, _INTL("The server didn't answer. Are you online?")] unless d
        return [false, d["reason"].to_s] if d["event"] == "ocarina_share_fail"
        [true, _INTL("Unshared.")]
      end

      def label(s)
        format("%s - %s (%d:%02d)", s[:name], s[:owner], s[:secs] / 60, s[:secs] % 60)
      end
    end
  end
end

if defined?(NetworkClient)
  %w[ocarina_share_ok ocarina_share_fail ocarina_list ocarina_song ocarina_unshare_ok].each do |ev|
    NetworkClient.on(ev) { |d| Ocarina::Online.got(d) }
  end
end
