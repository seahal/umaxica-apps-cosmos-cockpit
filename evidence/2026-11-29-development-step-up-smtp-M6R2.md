# Development App step-up SMTP

- Governance HEAD: `0ba421dae9c60a5dceb0a88b067ee726deac654d`. Verification used the uncommitted
  development configuration and step-up mailer changes in an already dirty checkout.
- `ruby -c` passed for both Ruby files.
  `bin/rubocop --cache false config/environments/development.rb app/mailers/email/app/step_up_mailer.rb`
  reported no offenses after formatting. The scoped diff passed `git diff --check`.
- A development Rails runner loaded the local SMTP override and built an App step-up message for an
  example.invalid address. The message used the configured host and credentials with implicit TLS
  and peer verification. The runner did not send the message or print any credentials.
- A separate development Rails runner authenticated to the configured SMTP endpoint over TLS without
  issuing a mail delivery command.
- A browser step-up request and inbox delivery have not been verified.
