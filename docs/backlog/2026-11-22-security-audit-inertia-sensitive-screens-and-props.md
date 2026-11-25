# Large remaining Inertia footprint on sensitive identity, credential, and admin screens

Status: open (Medium finding from 2026-11-22 security audit).
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-21-base-inertia-render-inventory.md`](2026-11-21-base-inertia-render-inventory.md).

## Affected locations

- `Gemfile:112`, `package.json:32-33`, `config/initializers/inertia_rails.rb:5-12`
- 96 `render inertia:` calls across ~59 controllers and 5 concerns under `app/controllers/base/{app,com,org}/`
- `app/controllers/base/app/secret_issuances_controller.rb:27-42` (line 32 passes
  `authenticity_token: form_authenticity_token` directly into Inertia props)
- `app/controllers/base/org/identity/secret_credentials_controller.rb:44-82`, `187-206` (`#new`
  places `@raw_secret_credential.first(4)` in `form.name`; `#create` and `#destroy` redirect
  without setting `session[:inertia_clear_history] = true`)

## Observation

Every prop passed to `render inertia:` is serialized into browser `history.state` (encrypted via
`sessionStorage` under `config.encrypt_history = true`). Any exit path that fails to clear history
or evict `sessionStorage` leaves sensitive identity, credential, and enforcement-case props
accessible via browser Back navigation.

## Recommended remediation

- Remove `authenticity_token` from `Base::App::SecretIssuancesController#show` Inertia props
  (relying on `X-CSRF-Token` from the meta tag or a standard ERB form).
- Set `session[:inertia_clear_history] = true` on `Base::Org::Identity::SecretCredentialsController#create`
  and `#destroy`.
- Continue migrating authenticated and ceremony Inertia screens to server-rendered ERB and retire
  `inertia_rails` / `@inertiajs/react`.
