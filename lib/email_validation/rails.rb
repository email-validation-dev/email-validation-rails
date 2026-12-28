# frozen_string_literal: true

# ActiveModel validator for email-validation.org:
#
#   class User < ApplicationRecord
#     # checked only when the address is new or changed
#     validates :email, presence: true,
#       deliverable_email: { if: :will_save_change_to_email? }
#   end
#
# Docs: https://email-validation.org/docs/guides/rails/
require "digest"
require "active_model"
require "email_validation_sdk"
require_relative "rails/version"
require_relative "rails/configuration"
require_relative "rails/checker"
require_relative "../deliverable_email_validator"

I18n.load_path << File.expand_path("../../config/locales/en.yml", __dir__)

module EmailValidation
  # The form rule: settings (EmailValidation::Rails.configure) and the shared checker.
  module Rails
    @mutex = Mutex.new

    class << self
      # The settings; change them in config/initializers/email_validation.rb.
      def config
        @mutex.synchronize { @config ||= Configuration.new }
      end

      def configure
        yield config
        reset!
        config
      end

      # The checker for the current settings (its client keeps its connections).
      def checker
        @mutex.synchronize { @checker ||= Checker.new(@config ||= Configuration.new) }
      end

      # Forgets the checker and its client, so the next check uses the settings as they are now.
      def reset!
        @mutex.synchronize { @checker = nil }
      end

      # Back to the defaults (tests).
      def reset_config!
        @mutex.synchronize do
          @config = nil
          @checker = nil
        end
      end
    end
  end
end
