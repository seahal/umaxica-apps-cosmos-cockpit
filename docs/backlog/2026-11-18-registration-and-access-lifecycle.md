# Registration eligibility and credential lifecycle across Base and Access

Decision deferred after the 2026-11-18 source review. The principal eligibility issue below depends
on an unfinished Client having a valid Visa ID Token or an existing live RP session. The review did
not establish that Visa issues such a token or that affected accounts exist.

## Unfinished APP registrations

The Client model lists `UNVERIFIED_WITH_SIGN_UP` as an unfinished registration status. Its
`sign_in_allowed?` predicate rejects that status, while `login_allowed?` can accept it. Base's
writer-side identity lookup uses the latter predicate. The Client email listing then authorizes by
actor type and selects that Client's email records. This leaves eligibility dependent on upstream
issuance and the state of any existing RP session. Resolving the issue requires identifying eligible
historical rows and agreeing which boundary enforces registration completion. A missing verified
email alone does not establish incomplete signup for an account registered by another method.
[Client statuses, lines 129–135](../../app/models/client.rb) ·
[Eligibility predicates](../../app/models/concerns/identity.rb) ·
[Existing model assertions](../../test/models/unfinished_registration_login_test.rb) ·
[Base identity resolution, lines 110–132](../../app/resolvers/base_zenith_identity_resolver.rb) ·
[Email listing](../../app/controllers/base/app/identity/emails_controller.rb)

## Observed safeguards

- Base APP and ORG start sign-in through a CSRF-protected POST. Base constructs the callback from a
  registered URI whose scheme, host, port and path match, generates a nonce, and binds the signed
  state to the browser session. The callback checks the authorization response issuer. The ID Token
  verifier checks the fixed algorithm, issuer key, audience, expiry, two-minute maximum lifetime and
  nonce. The RP writer consumes the JTI and checks the SID before installing the session.
  [Sign entry](../../app/controllers/concerns/oidc_rp_sign_entry.rb) ·
  [CSRF callbacks](../../app/controllers/base/app/application_controller.rb) ·
  [Redirect selection and nonce, lines 17–39 and 69–79](../../app/controllers/concerns/oidc_sso_initiator.rb)
  · [Callback state](../../app/controllers/concerns/oidc_callback.rb) ·
  [ID Token verification](../../app/adapters/oidc_op_id_token_verifier.rb) ·
  [Callback transaction](../../app/operations/rp_callback_committer.rb)
- The API checks issuer, audience, realm, client, signature and expiry, then reloads the live
  session on its writer. When resolving a Base browser actor, Governance also reloads the canonical
  actor, rejects a missing account and checks deactivation and login eligibility. Operator
  capability checks evaluate current account eligibility and grants. Administrative lock enforcement
  and the shared session secret have separate findings.
  [API verifier](../../app/adapters/base_api_authority_token_verifier.rb) ·
  [Canonical actor lookup](../../app/resolvers/base_zenith_identity_resolver.rb) ·
  [Operator capability, lines 302–318](../../app/models/operator.rb) ·
  [Lock and revocation](2026-11-18-administrative-lock-session-revocation.md) ·
  [Session secret](2026-11-18-base-session-credential-separation.md)
- Where Governance invokes Turnstile, the server submits the response token for verification. When
  the verifier reports an upstream outage, the degradation flag can allow the request. The live flag
  state was unverified. The promotional unsubscribe form checks Turnstile on its confirmation
  action. Its one-click POST authorizes the narrow unsubscribe operation with a token bound to the
  email and scope. [Server verification](../../app/controllers/concerns/cloudflare_turnstile.rb) ·
  [Degradation decision](../../app/services/turnstile_degradation.rb) ·
  [Unsubscribe actions](../../app/controllers/concerns/promotional_email_unsubscribe_actions.rb)

The promotional unsubscribe HMAC is derived from the email record's public ID, scope, purpose and
version. It contains no expiry or one-time consumption state. Old links can remain valid for the
same record while those inputs and the key stay unchanged. The operation is limited to promotional
preferences. A product decision could clarify how an old link should behave after a later opt-in.
Reset and invitation credentials have separate owners and lifetimes.
[Unsubscribe token construction](../../app/lib/promotional_email_unsubscribe_token.rb#L12).

## External guarantees awaiting evidence

The current route table exposes the Base RP entry and callback. The separate registration handoff
controller files have no matching route in the inspected table. The review found no local general
password-reset, invitation-issuance or end-user API-key authentication route. The withdrawal
re-entry page offers an email code, but its create action always raises an Access dependency error
before delivery. The public RP sign-in entry accepts no account identifier. These facts leave
external CAPTCHA enforcement, pre-verification feature access, password-change invalidation, API-key
revocation, and uniform status, size, redirect and timing across provider account states unverified.
[Route table](../../config/routes.rb) · [Base routes](../../config/routes/base.rb) ·
[Withdrawal re-entry, lines 13–21](../../app/controllers/concerns/withdrawal_ceremony_reentry.rb) ·
[Service ownership](../../README.md)

Verify deployed issuer origins, key separation, registered redirect URIs and event delivery with the
respective Visa, Jump and RP owners. A staging token with a different issuer or audience fails the
code checks. Evidence of distinct production and staging configuration is still needed. For reset
and invitation credentials, determine the issuing service's randomness, expiry, atomic single use
and behavior on repeated delivery. For email, OTP and SMS delivery, identify per-account,
destination, IP and provider limits and establish whether the CDN/WAF enforces independent quotas.
Base's own web controllers declare 300 requests per IP per minute, and its logout receiver declares
60 per IP per minute. A Valkey counter outage can disable the Rails limit while the store error
handler logs the failure. These limits do not establish credential-service quotas.
[Base web limit](../../app/controllers/base/app/application_controller.rb) ·
[Logout receiver limit](../../app/controllers/base/app/oidc/closures_controller.rb) ·
[Production rate-limit store](../../config/environments/production.rb) ·
[Store error handler](../../lib/umaxica/valkey/store_error_handler.rb)

Existing deferred work covers the corresponding delivery and abuse decisions.
[Password reset](2026-10-22-password-reset-abuse-policy.md) ·
[Invitation email](2026-10-22-invitation-email-abuse-policy.md) ·
[Login limits](2026-10-22-login-rate-limit-guarantees.md) ·
[Sign-in OTP](2026-10-22-sign-in-otp-resend-limits.md) ·
[Sign-up confirmation](2026-10-22-sign-up-confirmation-resend-limits.md) ·
[Email signup](2026-10-22-email-sign-up-delivery-limits.md) ·
[Telephone signup](2026-10-22-telephone-sign-up-delivery-limits.md) ·
[Step-up OTP](2026-10-22-step-up-email-otp-delivery-limits.md)
