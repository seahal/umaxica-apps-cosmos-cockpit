# Base App social link verification

Use this procedure before exposing Google or Apple link controls on the Base App provider
pages. The [settings spec](../../specs/base-app-social-identity-management/spec.md) defines the
exposure gate and the [start handoff contract](../../specs/base-app-social-identity-management/contracts/settings-link-start-handoff-draft.md)
defines the two-site browser exchange.

## Prerequisites

- Use an approved environment with isolated test accounts and both Base App and Access on their
  configured HTTPS origins. Apply the Base App RP attempt and principal audit migrations in that
  environment.
- Configure each provider's existing Access App client and registered callback. The callbacks are
  `/social/google/callback` and `/social/apple/callback` on the Access origin. The Access
  provider flags `social_ceremony_app_google` and `social_ceremony_app_apple` must be enabled
  in the approved exercise environment.
- Verify the services can read one another's signed-operation JWKS. Use the existing PS256
  signing keys for messages and a separate 3072-bit RSA recipient key pair for the handoff
  envelope.
- The environment's Access operator provisions the private PEM at Rails credential
  `social_link.access_recipient_private_key`. The Base App operator configures the matching
  public PEM at `social_link.access_recipient_public_key`. Distribute only the public PEM
  between services. Confirm both operators derive the same public-key fingerprint before the
  exercise. Keep the key values in the approved credential stores.

## Exercise

1. Sign in to an existing test Client using Google and again using Apple. Record the target
   environment and observed Security Mode, including that the released binding cannot sign in.
2. In the approved test environment, enable `base_app_google_link_available` and
   `base_app_apple_link_available` for the exercise. Both flags default to disabled.
   In Base App, begin the settings flow with valid Step-Up and follow the Access confirmation,
   provider verification and return. Use the protected Base App POST to commit. Repeat for the
   other provider with the same Client. Check the direct provider pages and one linked audit
   receipt per operation.
3. Cancel at the provider and repeat a completed confirmation. Use a separate browser session to
   confirm the return handle cannot commit there. Record the resulting provider status and event
   counts.
4. Unlink one provider. Verify that the existing session and other provider still work. Revisit
   each provider from the identity hub.
5. Record results without tokens, credentials, provider subjects or request URLs carrying
   protected parameters. Enable the production flags only after the accepted criteria and
   both-provider exposure gate pass, under the production rollout approval.

During a failed exercise, keep the affected controls hidden and stop at the first failing
boundary. Preserve the RP attempt and audit history for diagnosis. If a recipient key changes
between issuance and redemption, start a new attempt after the matching key pair is installed.
