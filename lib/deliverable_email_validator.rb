# frozen_string_literal: true

# In an Active Record model, only when the address is new or changed:
#
#   validates :email, deliverable_email: { if: :will_save_change_to_email? }
#   validates :email, deliverable_email: { fail_on: %w[invalid disposable], fail_open: false, message: "…",
#                                          if: :will_save_change_to_email? }
#
# In any other ActiveModel class (a form object):
#
#   validates :email, deliverable_email: true
#
# stop_on_remove: true also refuses an address whose action is +remove+, whatever its status: a known spam trap or
# complainer is +valid+ with that action.
#
# The error types are email_invalid, email_disposable, email_refused, email_catch_all, email_unknown and
# email_unavailable, with their messages under errors.messages in config/locales/en.yml (translate or override them in your locale files).
class DeliverableEmailValidator < ActiveModel::EachValidator
  def check_validity!
    EmailValidation::Rails::Configuration.statuses(options[:fail_on]) if options.key?(:fail_on)
    return if options[:stop_on_remove].nil?

    EmailValidation::Rails::Configuration.boolean(options[:stop_on_remove], "stop_on_remove")
  end

  def validate_each(record, attribute, value)
    return if unchanged?(record, attribute)

    verdict = EmailValidation::Rails.checker.verdict(
      value, fail_on: options[:fail_on], fail_open: options[:fail_open], stop_on_remove: options[:stop_on_remove]
    )
    return if verdict.nil?

    record.errors.add(attribute, :"email_#{verdict}", **options.slice(:message))
  end

  private

  # What the class of a saved model must define: Active Record's and Mongoid's do. A form object is always checked, also
  # one that passes these questions on to a saved record (SimpleDelegator, delegate_missing_to): its address is its own.
  TRACKS_CHANGES = %i[persisted? has_attribute? will_save_change_to_attribute?].freeze
  private_constant :TRACKS_CHANGES

  # A model is validated at every save: a user whose mailbox has died since must still be able to save a new password.
  # So the address a record was saved with is not checked again, whatever the model's own condition.
  def unchanged?(record, attribute)
    return false unless TRACKS_CHANGES.all? { |method| record.class.method_defined?(method) } && record.persisted?

    # Rails looks for a change under the attribute's own name only, never under an alias_attribute; Mongoid has none
    aliases = record.class.respond_to?(:attribute_aliases) ? record.class.attribute_aliases : {}
    name = aliases.fetch(attribute.to_s, attribute.to_s)
    record.has_attribute?(name) && !record.will_save_change_to_attribute?(name)
  end
end
