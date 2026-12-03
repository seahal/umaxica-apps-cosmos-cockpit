# Contact addition verification

Cockpit HEAD when this follow-up started: `3ba548cd1`. Changes are uncommitted.

## Tests added to `rp_first_method_enrollment_test`

- A client with a passkey adds an email through `settings_email_admission` /
  `settings_email_candidate`. The stored status is `VERIFIED`, and
  `ClientSecretIdentityResolverQuery` resolves that email to the same client.
- A client with a verified email and a passkey adds a telephone the same way, and the number
  resolves to that client.
- Addition is refused when no Step-Up method exists. A proved attempt whose `expires_at` is in the
  past does not create a contact.
- An addition whose destination is already an effective binding of another client does not commit.

These cover the backlog's identity outcome, Step-Up refusal, expired proof, and uniqueness loser.
They do not drive the Auth browser from social sign-up through a WebAuthn assertion.

## Command

`bin/rails test` for the four new examples in `test/operations/rp_first_method_enrollment_test.rb` —
0 failures. `bin/rubocop` on that file — no offenses.
