# Development App step-up email delivery

- Governance HEAD `0ba421dae9c60a5dceb0a88b067ee726deac654d`, Access HEAD
  `998c197770e28b214a4405704d991c24cad51477`. Both checkouts had relevant uncommitted changes.
  Governance also used ignored local SMTP configuration. The Access rotation regression run
  completed 58 tests with 946 assertions and two failures reproduced on the prior implementation.
  The added rotation and refusal cases passed, including authorization code redemption after zero,
  one, and three root rotations.
- The first recorded email delivery attempt at 14:51 JST reached Governance and failed at SMTP with
  `550 5.7.1 Email sending is not enabled for domain umaxica.app`. Access recorded
  `email_delivery_state = failed` and returned HTTP 422. In the later HTTP 409 attempt, Access
  passed the root/grant check, found the same previous ceremony still within its lifetime, and
  rolled back at `BaseStepUpEmail.bind_record!` before calling Governance.
- The development-only sender was changed to `alert@email.umaxica.app`, using the same sending
  domain as Access App OTP. An authenticated SMTP probe returned `250` to `MAIL FROM` and reset the
  transaction before supplying a recipient. RuboCop and the scoped diff check passed. See
  [sender verification](2026-11-29-development-step-up-sender-P4R8.md).
- Governance was restarted with the updated local environment and `/health` returned HTTP 200. The
  restarted web launcher had both the SMTP override and the new sender.
- The subsequent browser attempt returned HTTP 429 on `GET /verification/email`. Access's App
  step-up controller shares a five-request, one-minute limit across its actions. The request stopped
  before the email choice action and no delivery POST occurred.
- A new browser attempt after the cooldown returned HTTP 403 on the same GET. Governance handled the
  authentication proof and queried verified, effective email bindings. A read-only development Rails
  runner confirmed zero email records and zero usable choices for the account from that request.
  Access requires a nonempty choice list. This attempt produced no delivery POST.
- Recipient acceptance and inbox delivery remain unverified. End-to-end verification requires a
  development account with an accessible, verified email address and access to its inbox. The
  recipient must also meet the configured Cloudflare account's delivery restrictions.
