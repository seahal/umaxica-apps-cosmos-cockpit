# Development App step-up sender

- Governance HEAD `0ba421dae9c60a5dceb0a88b067ee726deac654d`. Verification included uncommitted
  changes to the development configuration and step-up mailer, plus ignored local environment
  settings.
- The Access App OTP sender is configured on `email.umaxica.app`. A Governance development Rails
  runner built a step-up message using `alert@email.umaxica.app` and the configured Cloudflare SMTP
  connection. Peer-verified TLS and authentication succeeded. The server returned `250` to
  `MAIL FROM`, then the probe reset the SMTP transaction before providing any recipient.
- A second runner with the development step-up SMTP override disabled built a message using
  `alert@umaxica.app`.
- `bin/rubocop --cache false config/environments/development.rb app/mailers/email/app/step_up_mailer.rb`
  and `git diff --check` passed. The existing web process was not relaunched, and recipient
  acceptance and inbox delivery were not checked.
