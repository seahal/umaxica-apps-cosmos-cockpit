# Replace Development-Only Registration Keys and Adopt AWS KMS Key Provider (2026-11-25)

Status: pending (deferred for follow-up implementation).

## Context

- Base App email registration H1 (`app/adapters/base_app_email_h1_message.rb`) and H3
  (`app/adapters/base_app_email_h3_message.rb`, `app/values/base_app_h3_envelope.rb`,
  `app/adapters/client_auth_credential_record_verifier.rb`) currently depend on
  `BaseAppH3DevelopmentKeys` and `DEVELOPMENT_H3_KID`.
- `BaseAppH3DevelopmentKeys` raises `Unavailable` outside `Rails.env.development?`, causing
  `Base::App::Registration::StartsController#show` to return 503 (`registration.handoff_refused`,
  `kind=start`, `reason=unavailable`) in non-development environments.
- The mirror development-only loader exists in Access (`umaxica-apps-cosmos-access`).
- Related earlier item: `docs/backlog/2026-11-22-security-audit-info-hardening.md` (item 6).

## Preparation Already Completed (2026-11-25)

- Added `gem "aws-sdk-kms", require: false` (`aws-sdk-kms 1.145.0`) to both Governance (`Gemfile` /
  `Gemfile.lock`) and Access (`umaxica-apps-cosmos-access/Gemfile` / `Gemfile.lock`).
- Added `FIXME` rename markers to `app/adapters/base_app_email_h1_message.rb`,
  `app/adapters/base_app_email_h3_message.rb`, and
  `app/adapters/client_auth_credential_record_verifier.rb` for future role-based renaming.

## Target Design

1. **Unified code path across environments**:
   - Keep signature verification, decryption, signing, and registration flows identical across
     `development`, `test`, and `production`; vary only key configuration and KMS endpoint.
   - Never bypass `Rails.env.development?` checks to use development keys in production.
2. **AWS KMS + local emulation**:
   - Use `Aws::KMS::Client` (`aws-sdk-kms`) in production and point `endpoint:` to a local KMS
     emulator (such as `fakecloud` or `local-kms`) in development.
   - Verify whether the chosen local emulator supports asymmetric `RSA_3072` with
     `RSAES_OAEP_SHA_256`, `RSASSA_PSS_SHA_256`, and `RSASSA_PKCS1_V1_5_SHA_256`; if any algorithm
     is unsupported locally, isolate KMS calls behind a thin adapter that can use a local OpenSSL
     implementation in development/test.
3. **OP signing keys (`PS256` and `RS256`)**:
   - RP remains `PS256` only; OP must support both `PS256` and `RS256` for spec compliance.
   - Provision separate KMS signing keys (`KeyUsage: SIGN_VERIFY`) for `PS256`
     (`RSASSA_PSS_SHA_256`) and `RS256` (`RSASSA_PKCS1_V1_5_SHA_256`), each restricted by IAM
     `kms:SigningAlgorithm` conditions.
   - Publish both public keys in OP JWKS (`/.well-known/jwks.json`) with distinct `kid` and `alg`,
     and advertise both in OIDC Discovery.
4. **Registration handoff keys (Governance + Access)**:
   - Provision separate keys per environment for H1 recipient decryption, H3 recipient decryption,
     and Auth credential record signing, replacing `BaseAppH3DevelopmentKeys` and
     `DEVELOPMENT_H3_KID` on both sides.
5. **Observability and diagnostics**:
   - Distinguish the 503 causes in `StartsController` logs (`app_registration_available` disabled,
     Auth JWKS fetch failure, decryption key unavailable, `EnforcementUnavailable`) while keeping
     the fixed 503 plain-text response unchanged.
   - Confirm production running revision, `:app_registration_available` flag state, and production
     logs around `registration.handoff_refused` when production access is available.
6. **Follow-up naming cleanup**:
   - Rename `H1`/`H3` adapters, values, and models to role-based names once the key provider
     migration is in place.
