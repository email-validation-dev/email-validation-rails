# frozen_string_literal: true

require_relative "lib/email_validation/rails/version"

Gem::Specification.new do |spec|
  spec.name = "email-validation-rails"
  spec.version = EmailValidation::Rails::VERSION
  spec.authors = ["email-validation.org"]
  spec.email = ["support@email-validation.org"]
  spec.summary = "ActiveModel validator for email-validation.org: rejects undeliverable addresses in forms."
  spec.description = "validates :email, deliverable_email: true checks the address with the email-validation.org " \
                     "API, caches the result in Rails.cache and fails open when the API cannot answer."
  spec.homepage = "https://email-validation.org/integrations/rails/"
  spec.required_ruby_version = ">= 3.3"
  spec.license = "MIT"

  spec.metadata = {
    "homepage_uri" => spec.homepage,
    "documentation_uri" => "https://email-validation.org/docs/guides/rails/",
    "source_code_uri" => "https://github.com/email-validation-dev/email-validation-rails",
    "rubygems_mfa_required" => "true"
  }

  spec.files = Dir["lib/**/*.rb", "config/locales/*.yml"] + %w[README.md CHANGELOG.md LICENSE]
  spec.require_paths = ["lib"]

  spec.add_dependency "activemodel", ">= 7.1", "< 9"
  spec.add_dependency "email-validation-sdk", "~> 1.0"
end
