# frozen_string_literal: true

module EmailValidation
  module Rails
    # The settings, with their defaults. The key and the endpoint come from EV_API_KEY and EV_BASE_URL unless set.
    class Configuration
      # The statuses a validator may fail on (valid always passes).
      FAILABLE = %w[invalid disposable catch_all unknown].freeze

      # +api_key+: your key (default ENV["EV_API_KEY"]; never in code). +base_url+: the US endpoint by default; for EU
      # data residency EmailValidation::EU_BASE_URL (the same key works). Set but empty or blank: nothing is sent.
      attr_writer :api_key, :base_url
      # +fail_on+: the statuses that fail (catch_all and unknown pass unless listed). +block_disposable+: also fail
      # disposable addresses.
      attr_accessor :fail_on, :block_disposable
      # +stop_on_remove+: true also fails every address whose action is +remove+, whatever its status (a known spam trap is
      # +valid+). Default false.
      attr_accessor :stop_on_remove
      # +fail_open+: a check that cannot finish (timeout, no connection, a 5xx or 429 answer, no credits, no key)
      # passes and logs a warning; false fails the field with the "unavailable" message.
      attr_accessor :fail_open
      # +timeout+: seconds the API may spend (5 to 15). +client_timeout+: seconds this app waits, a few above it.
      attr_accessor :timeout, :client_timeout
      # +cache+: where results are kept (default Rails.cache), +cache_ttl+: for how long (seconds). Keys are a hash of
      # the address; unknown results are never kept.
      attr_writer :cache, :logger
      attr_accessor :cache_ttl
      # +transport+: replaces the SDK's HTTP transport (a proxy, or a test's stub).
      attr_accessor :transport

      def initialize
        @fail_on = %w[invalid]
        @block_disposable = false
        @stop_on_remove = false
        @fail_open = true
        @timeout = 5
        @client_timeout = 8
        @cache_ttl = 3600
      end

      def api_key
        key = @api_key || ENV.fetch("EV_API_KEY", nil)
        key.to_s.strip.empty? ? nil : key.to_s.strip
      end

      # Only an absent +base_url+ and EV_BASE_URL mean the US endpoint. One that is set but empty or blank is "", and a
      # check then sends nothing (base_url_empty): an EU setup whose setting came through empty never reaches the US.
      def base_url
        url = @base_url || ENV.fetch("EV_BASE_URL", nil)
        return EmailValidation::DEFAULT_BASE_URL if url.nil?

        url.to_s.strip.empty? ? "" : url.to_s.sub(%r{/+\z}, "")
      end

      # The setting an empty +base_url+ came from, for the warning.
      def base_url_setting
        @base_url.nil? ? "EV_BASE_URL" : "base_url"
      end

      def cache
        return @cache if @cache
        return ::Rails.cache if defined?(::Rails.cache) && ::Rails.cache

        nil
      end

      def logger
        return @logger if @logger
        return ::Rails.logger if defined?(::Rails.logger) && ::Rails.logger

        nil
      end

      # The statuses that fail by default: +fail_on+, plus disposable when +block_disposable+ is on.
      def default_fail_on
        statuses = Array(fail_on).map(&:to_s)
        statuses << "disposable" if block_disposable
        self.class.statuses(statuses)
      end

      # The settings without the key ("[hidden]"), as the SDK's client shows itself: safe for logs, consoles and
      # error trackers.
      def inspect
        "#<#{self.class.name} api_key=#{api_key ? "[hidden]" : "nil"} base_url=#{base_url.inspect} " \
          "fail_on=#{fail_on.inspect} block_disposable=#{block_disposable.inspect} " \
          "stop_on_remove=#{stop_on_remove.inspect} fail_open=#{fail_open.inspect} " \
          "timeout=#{timeout.inspect} client_timeout=#{client_timeout.inspect} cache_ttl=#{cache_ttl.inspect}>"
      end
      alias to_s inspect

      def pretty_print(pp)
        pp.text(inspect)
      end

      # A true or false setting: anything else is a mistake, never "off".
      def self.boolean(value, name)
        return value if [true, false].include?(value)

        raise ArgumentError, "email-validation: #{name} must be true or false; got #{value.inspect}"
      end

      def self.statuses(list)
        picked = Array(list).map(&:to_s).uniq
        unknown = picked - FAILABLE
        unless unknown.empty?
          raise ArgumentError, "email-validation: a validator fails only on #{FAILABLE.join(", ")}; got #{unknown.inspect}"
        end

        picked
      end
    end
  end
end
