# Changelog

All notable changes to `email-validation-rails`. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the gem uses [Semantic Versioning](https://semver.org/).

## [0.2.6] - 2026-12-30

- `stop_on_remove`: also refuses every address whose result has the action `remove`, whatever its status and whatever
  `fail_on` says. A known spam trap or complainer is `valid` with the action `remove`; the person gets the error type
  `email_refused` and a neutral sentence. An `unknown` result is never refused by it. It is off unless you set it, so
  an update alone refuses nobody else. To turn it on: `deliverable_email: { stop_on_remove: true }` on one validation,
  or `c.stop_on_remove = true` in the initializer. With it on, an answer kept before may be asked for once more, for
  one credit. You need not empty your cache.

## [0.2.5] - 2026-12-23

- A full mailbox and a `catch_all` are kept for 24 hours at most, as in our API, whatever `cache_ttl` says.
  An answer kept before this update stays until its old time is over and then ends by itself: do not empty your cache for it.

## [0.2.4] - 2026-12-23

- Security fixes. Please update to 0.2.4.

## [0.2.3] - 2026-12-22

- Security fixes. Please update to 0.2.3.

## [0.2.2] - 2026-12-22

### Fixed

- An Active Record model that is saved again with the same address is not checked again. Rails validates at every save,
  so with `deliverable_email: true` a user whose mailbox had died since could save nothing any more, not even a new
  password. The same goes for a Mongoid document. A new record and a changed address are checked as before, and so is
  every other ActiveModel class.
- The README and the comments show the rule with `if: :will_save_change_to_email?`, which does the same in your model.

## [0.2.1] - 2026-12-22

### Security

- Security fixes. Please update to 0.2.2.

### Changed

- The README says which Rails versions to use: 8.0.5.2, 8.1.4.1 or later. The gem's code and range are unchanged.

## [0.2.0] - 2026-12-19

### Changed

- An endpoint that is set but empty or blank (`c.base_url = ""` or an `EV_BASE_URL` that is set but empty) is now
  refused, like any endpoint the gem will not use: nothing is sent, every check logs one warning with
  `code=base_url_empty` that names the setting, and `fail_open` decides (by default the address passes unchecked).
  Before, it silently meant the US endpoint, so a setup for EU data residency whose setting came through empty sent its
  addresses to the US. Not setting it (or `nil`) still means the US endpoint. If your setup passes an empty value,
  unset it or give an endpoint.

## [0.1.1] - 2026-12-15

### Changed

- Needs Ruby 3.3 or later (`required_ruby_version >= 3.3`); Ruby 3.2 is no longer supported.

## [0.1.0] - 2026-11-27

First release.

### Added

- `validates :email, deliverable_email: true`: an ActiveModel validator that checks the address with the
  email-validation.org API through the official Ruby SDK (`email-validation-sdk` 1.x) and fails the statuses in
  `fail_on` (default `invalid`; `block_disposable` adds `disposable`).
- Fails open by default: a check that cannot finish (a timeout, no connection, a 5xx or 429 answer, no credits, no
  key) lets the address through and logs a warning without the address; `fail_open: false` adds the error
  `email_unavailable` instead.
- Results other than `unknown` are kept in `Rails.cache` (or `c.cache`) for `cache_ttl` seconds under a SHA-256 hash
  of the trimmed, lower-cased address, so a form sent again is not charged again.
- English messages under `errors.messages` for `email_invalid`, `email_disposable`, `email_catch_all`,
  `email_unknown` and `email_unavailable`.
- Settings in `EmailValidation::Rails.configure`: `api_key` (default `EV_API_KEY`), `base_url` (default
  `EV_BASE_URL`, else the US endpoint; `EmailValidation::EU_BASE_URL` for EU data residency; https only), `fail_on`,
  `block_disposable`, `fail_open`, `timeout`, `client_timeout`, `cache` and `cache_ttl`.
- The key stays out of logs, the cache and `inspect`. An answer's error code and request id are logged only in the
  API's own shape, and never when they hold part of the key. Only the five statuses are cached. The settings and the
  checker show the key as `[hidden]`.
