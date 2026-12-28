# frozen_string_literal: true

module EmailValidation
  module Rails
    # One check per address with POST /v1/validate, and the decision. One credit per completed check (unknown
    # results, malformed addresses and the sandbox test addresses are free); a result is kept in the cache under a
    # hash of the normalised address, so a form sent again is not charged again.
    class Checker
      # The verdict when the check could not finish and the validator fails closed.
      UNAVAILABLE = "unavailable"
      # A full mailbox and a +catch_all+ may soon be another answer: kept this long at most, whatever +cache_ttl+ says.
      ASK_AGAIN_S = 86_400
      # The API's own syntax rules, so a malformed address is refused here and never sent; each refuses only what the
      # API refuses as malformed. Nowhere: a control, space or invisible character.
      FORBIDDEN = /[\u0000-\u0020\u007f-\u00a0\u00ad\u1680\u180e\u2000-\u200f\u2028-\u202f\u205f-\u2064\u2066-\u206f\u3000\ufeff\ufff9-\ufffb]/
      # The local part: ASCII atext runs joined by single dots (no quoted or non-ASCII forms), at most 64 characters.
      LOCAL = /\A[A-Za-z0-9!\#$%&'*+\/=?^_`{|}~-]+(?:\.[A-Za-z0-9!\#$%&'*+\/=?^_`{|}~-]+)*\z/
      # Each domain label: 1 to 63 letters (IDN included), digits or inner hyphens.
      LABEL = /\A(?!-)[^!-,\/:-@\[-`{-~]{1,63}(?<!-)\z/
      # Leading and trailing white space, as a browser's or the API's trim takes it off.
      PADDING = /\A[[:space:]\ufeff]+|[[:space:]\ufeff]+\z/
      # https, or plain http to this machine only: anywhere else the key would cross the network in clear
      SAFE_BASE_URL = %r{\A(?:https://|http://(?:localhost|127\.0\.0\.1|\[::1\])(?::[0-9]+)?(?:/|\z))}

      def initialize(config)
        @config = config
        @mutex = Mutex.new
      end

      # The form under which two addresses count as one: trimmed, before the @ A to Z in lower case, the domain in
      # lower case.
      def self.normalise(email)
        name, at, typed = email.strip.rpartition("@")
        domain = typed.unicode_normalize(:nfc).downcase
        own = !domain.ascii_only? && (domain.include?("\u03C2") || !domain.unicode_normalized?)
        name.downcase(:ascii) + at + (own ? "#{typed} " : domain)
      end

      # +value+ in UTF-8 without its padding; nil when it is not text in a known encoding.
      def self.trimmed(value)
        text = value.encode(Encoding::UTF_8)
        text.valid_encoding? ? text.gsub(PADDING, "") : nil
      rescue EncodingError
        nil
      end

      # False only for what the API refuses as malformed: then nothing is sent.
      def self.shaped?(email)
        return false if email.length > 254 || FORBIDDEN.match?(email)

        local, at, domain = email.rpartition("@")
        return false if at.empty? || local.length > 64 || !LOCAL.match?(local) || domain.length > 253

        labels = domain.split(".", -1)
        labels.size > 1 && labels.all? { |label| LABEL.match?(label) } && !/\A[0-9]+\z/.match?(labels.last)
      end

      # A hash of the address, never the address itself.
      def cache_key(email)
        "email-validation:#{Digest::SHA256.hexdigest("#{@config.base_url}|#{self.class.normalise(email)}")}"
      end

      # nil when the value passes; else a failing status, or "unavailable".
      def verdict(value, fail_on: nil, fail_open: nil)
        failing = fail_on.nil? ? @config.default_fail_on : Configuration.statuses(fail_on)
        return nil if value.nil?
        return failing.include?("invalid") ? "invalid" : nil unless value.is_a?(String)

        email = self.class.trimmed(value)
        return nil if email == "" # empty is presence's decision
        # not an address the API would check (it refuses it as malformed): nothing is sent
        return failing.include?("invalid") ? "invalid" : nil unless email && self.class.shaped?(email)

        status = status(email, fail_open.nil? ? @config.fail_open : fail_open)
        return nil if status.nil?

        status == UNAVAILABLE || failing.include?(status) ? status : nil
      end

      # Never the key: the settings show it as "[hidden]", and the checker keeps only a hash of it.
      def inspect
        "#<#{self.class.name} config=#{@config.inspect}>"
      end
      alias to_s inspect

      def pretty_print(pp)
        pp.text(inspect)
      end

      private

      def status(email, fail_open)
        cache = @config.cache
        key = cache_key(email)
        cached = cache&.read(key)
        return cached if cached.is_a?(String) && (["valid"] + Configuration::FAILABLE).include?(cached)

        api_key = @config.api_key
        return unfinished(fail_open, code: "no_api_key") if api_key.nil?
        # set but empty or blank: never the US default, so an EU setup whose setting came through empty sends nothing
        return unfinished(fail_open, code: "base_url_empty", hint: empty_base_url) if @config.base_url.empty?
        # never sends the key over plain http to another host (an EV_BASE_URL typo or a planted value)
        return unfinished(fail_open, code: "base_url_not_https") unless SAFE_BASE_URL.match?(@config.base_url)

        begin
          result = client(api_key).validate(email, timeout: Integer(@config.timeout))
        rescue EmailValidation::Error => e
          # the code, HTTP status and request id only, in our shape: never the address, the API's message or the key
          return unfinished(fail_open, code: code_of(e.code, api_key), status: e.status,
                                       request_id: request_id_of(e.request_id, api_key))
        end
        # an unknown result may be known a little later, and asking again is free: it is not kept; nor is a status
        # that is not one of ours (an answer that quotes the key)
        if cache && (["valid"] + Configuration::FAILABLE - ["unknown"]).include?(result.status)
          soon = result.status == "catch_all" || result.reason == "mailbox_full"
          ttl = Integer(@config.cache_ttl)
          cache.write(key, result.status, expires_in: soon ? [ttl, ASK_AGAIN_S].min : ttl)
        end
        result.status
      end

      # True when +text+ holds 12 or more characters of the key in a row: such a value is never logged.
      def shares_key?(text, key)
        return key != "" && text.include?(key) if key.length < 12

        (0..(key.length - 12)).any? { |i| text.include?(key[i, 12]) }
      end

      # One of our error codes (lower case, digits and _), else nil.
      def code_of(value, key)
        value.is_a?(String) && /\A[a-z][a-z0-9_]{0,63}\z/.match?(value) && !shares_key?(value, key) ? value : nil
      end

      # A request id of our shape (req_ and letters or digits), else nil.
      def request_id_of(value, key)
        value.is_a?(String) && /\Areq_[A-Za-z0-9]{1,60}\z/.match?(value) && !shares_key?(value, key) ? value : nil
      end

      def empty_base_url
        "#{@config.base_url_setting} is set but empty; unset it to use #{EmailValidation::DEFAULT_BASE_URL}, or set it " \
          "to #{EmailValidation::EU_BASE_URL} for EU data residency"
      end

      def unfinished(fail_open, code:, status: nil, request_id: nil, hint: nil)
        @config.logger&.warn(
          "email-validation: the address could not be checked; it was " \
          "#{fail_open ? "accepted (fail open)" : "refused (fail closed)"} " \
          "(code=#{code} status=#{status.inspect} request_id=#{request_id.inspect})#{": #{hint}" if hint}"
        )
        fail_open ? nil : UNAVAILABLE
      end

      def client(api_key)
        # a hash of the key, not the key, tells a changed key apart
        digest = Digest::SHA256.hexdigest(api_key)
        @mutex.synchronize do
          @client = nil if @client_key != digest
          @client_key = digest
          # a visitor is waiting: one attempt, never a retry
          @client ||= EmailValidation::Client.new(
            api_key: api_key, base_url: @config.base_url, timeout: @config.client_timeout, max_retries: 0,
            transport: @config.transport
          )
        end
      end
    end
  end
end
