# Base App first Step-Up method

Status: verified. The owner accepted this change on 2026-11-29. See the
[local verification record](../../evidence/2026-11-29-base-app-first-step-up-method-N7K2.md) for
scope and limitations.

A signed-in App client in Normal security mode who has never registered a Step-Up method can choose
a passkey, verified email, or authenticator app from the verification page. Base binds the attempt
to its account, session, browser and chosen method. Access executes the proof. Base commits the
credential after confirming the proof and rechecking eligibility under the client lock.

- AC-1: The first-registration chooser offers all three methods only to an eligible Normal client.
  Existing credential history, including revocation or removal, does not authorize recovery here.
- AC-2: Email requires proof of the candidate address and TOTP requires a valid code for the
  candidate seed. Signup and ordinary Step-Up proofs cannot authorize registration.
- AC-3: Another account, session, browser, or method cannot complete the attempt. Expiry, sign-out,
  loss of eligibility for the chosen method, or another completed first registration prevents a new
  credential write.
- AC-4: Retrying successful completion does not register a second credential. A successful method is
  available for subsequent Step-Up. Sensitive proof material stays out of URLs and diagnostics.
- AC-5: Adding credentials to an already configured client still requires the existing
  authorization. Org, Advanced-mode enrollment policy and account recovery retain their existing
  owners.

The first-method exception to AC-1 in the
[email addition specification](../base-app-email-addition/spec.md) applies only to this flow.
