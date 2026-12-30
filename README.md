# email-validation.org for Rails

An ActiveModel validator that fails addresses that cannot receive email, checked with the
[email-validation.org](https://email-validation.org/) API through the official Ruby SDK (`email-validation-sdk`).

```ruby
class User < ApplicationRecord
  # checked only when the address is new or changed
  validates :email, presence: true,
    deliverable_email: { stop_on_remove: true, if: :will_save_change_to_email? }

  validates :work_email, allow_blank: true,
    deliverable_email: { fail_on: %w[invalid disposable], stop_on_remove: true, fail_open: false,
                         if: :will_save_change_to_work_email? }
end
```

Rails runs a model's validations at every save. A user whose mailbox has died since must still be able to save a new
password, so an address that has not changed is not checked again. The `if:` says so where everybody reads it, and from
version 0.2.2 the validator leaves an unchanged address of a saved record alone also without it. A form object that is
not an Active Record model has no `will_save_change_to_…?`: write `deliverable_email: { stop_on_remove: true }` there.

Docs: https://email-validation.org/docs/guides/rails/. ActiveModel 7.1 or newer and Ruby 3.3 or later (tested
with ActiveModel 8.1); works in any ActiveModel class, with or without Rails.

**Please use Rails 8.0.5.2, 8.1.4.1 or later** (`bundle update rails`). Older versions, all of Rails 7 among them, have
[published weaknesses](https://github.com/rails/rails/security/advisories) of critical and high severity, in Rails
itself and not in this gem. The gem still runs on ActiveModel 7.1 and newer.

## Install

In your Gemfile:

```ruby
gem "email-validation-rails"
```

and `bundle install` (Bundler also installs the official Ruby SDK, `email-validation-sdk`). Set your API key in the
environment as `EV_API_KEY` (never in code).

## Settings

All optional, in `config/initializers/email_validation.rb`:

```ruby
EmailValidation::Rails.configure do |c|
  c.base_url = EmailValidation::EU_BASE_URL   # EU data residency (default: EV_BASE_URL, else the US endpoint); https only
                                              # (plain http only to localhost, 127.0.0.1 or [::1]; set but empty: no check)
  c.fail_on = %w[invalid]                      # catch_all and unknown pass unless listed
  c.block_disposable = false                   # true: also fail disposable addresses
  c.stop_on_remove = true                      # also fail every address to `remove` (default: false)
  c.fail_open = true                           # a check that cannot finish passes
  c.timeout = 5                                # seconds the API may spend
  c.client_timeout = 8                         # seconds this app waits
  c.cache_ttl = 3600                           # seconds a result stays in Rails.cache (c.cache = another store);
                                              # a full mailbox and a catch_all: 24 hours at most
end
```

`c.api_key` defaults to `ENV["EV_API_KEY"]`; to read it from credentials, `c.api_key = Rails.application.credentials.ev_api_key`.

## What it does

- **Stop on remove.** `stop_on_remove: true` (or `c.stop_on_remove = true` for every validator) also fails every address
  whose action is `remove`, whatever its status and whatever `fail_on` says: a known spam trap or complainer is `valid`
  with `remove`. An `unknown` result never fails by it. The default is `false`.
- **Fail open.** A check that cannot finish (a timeout, no connection, a 5xx or 429 answer, no credits, no key) lets
  the address through and writes a warning to `Rails.logger` with the error code and request id, never the address.
  With `fail_open: false` the field gets the error `email_unavailable`.
- **Fast.** The API may spend 5 seconds, the app waits 8, and nothing is retried. A malformed address is refused
  without a request.
- **One charge per address.** Each completed check costs one credit; `unknown` results, malformed addresses and the
  test addresses on `sandbox.email-validation.org` are free. A result is kept in `Rails.cache` under a SHA-256 hash
  of the trimmed, lower-cased address, so a form sent again is not charged again. `unknown` results are not kept.
- **Messages.** The error types `email_invalid`, `email_disposable`, `email_refused`, `email_catch_all`, `email_unknown` and
  `email_unavailable`, with English messages under `errors.messages` (`config/locales/en.yml`): translate or override
  them in your locale files, or pass `message:`. They never show the API's own error text.

## Licence

MIT (see `LICENSE`)
