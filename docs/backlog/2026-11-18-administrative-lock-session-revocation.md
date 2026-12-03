# Existing Base sessions after an administrative lock

Status: Focused runtime tests confirm an existing Base RP session and an already-issued internal API token are refused after administrative lock (2026-11-24). Deployed Access-to-RP stop delivery remains unverified. The Rails suite was interrupted at 4,504 runs, 21,282 assertions, 34 failures, and 1,501 errors; repository-wide RuboCop and Brakeman retain the findings recorded in the closeout evidence.

Decision deferred after the 2026-11-18 source review. The impact is high for accounts under an
incident or abuse lock that retain an active RP session. The administrative lock contract calls for
immediate loss of authenticated access.
[Administrative access lock contract, lines 48–62](../../adr/administrative-access-lock.md)

## Where a locked account can retain access

The lock transaction updates the canonical account's `access_state` and `token_valid_after_at`,
advances the authentication epoch and records an all-sessions stop event. Its after-commit handler
records the access event and raises an Access dependency error. Delivery of the stop to deployed
Access and back to every RP was unverified.
[Lock writer, lines 35–57](../../app/services/administrative_access_lock.rb) ·
[Stop recorder, lines 32–47](../../app/operations/identity_authentication_stop_recorder.rb)

Base reloads the canonical actor on the writer. It checks withdrawal and `login_allowed?`, which
tests lifecycle and blocked status IDs. An administrative lock is a separate persisted access state.
The resolver returns an otherwise eligible locked Client without checking that state or its token
cutoff. An existing live RP session can consequently retain access to the Client's own email
inventory until local expiry or separate revocation. The policy checks the actor's type and the
controller scopes the query to that actor.
[Actor lookup, lines 110–132](../../app/resolvers/base_zenith_identity_resolver.rb) ·
[Login eligibility](../../app/models/concerns/identity.rb) ·
[Lock and cutoff predicates](../../app/models/concerns/administrative_access_lockable.rb) ·
[Email policy](../../app/policies/client_email_policy.rb) ·
[Email listing, lines 20–23](../../app/controllers/base/app/identity/emails_controller.rb)

## What each revocation path commits

- Browser sign-out revokes the current local RP session on the writer before clearing its cookie and
  handing off to Visa. The API token verifier reloads the referenced session on each call, so a
  token tied to that revoked session fails even within its nominal lifetime.
  [Local logout, lines 52–72 and 145–151](../../app/controllers/concerns/oidc_rp_logout_launcher.rb)
  · [API verification, lines 109–143](../../app/adapters/base_api_authority_token_verifier.rb)
- A verified Visa Back-Channel Logout commits the replay receipt, SID revocation and matching local
  session revocations in one RP writer transaction. The observed guarantee begins when that cell
  receives the event. [Receiver](../../app/controllers/concerns/rp_backchannel_logout_endpoint.rb) ·
  [Cell transaction, lines 27–52](../../app/operations/rp_cell_session_revoker.rb)
- The Support UI relays a forced-revocation request. The owner checks the operator's policy and
  requires owner-side step-up. The owner mutation raises `AccessOpDataUnavailableError`; the
  emergency-revoke and purge service methods also raise. A Support request therefore supplies no
  evidence that an account's sessions across devices have been revoked.
  [Support relay](../../app/controllers/base/org/support/clients/revocations_controller.rb) ·
  [Owner action, lines 80–83 and 141–143](../../app/controllers/base/org/api/v0/support/accounts_controller.rb)
  · [Revocation service](../../app/services/account_session_revocation.rb)

## Decision to revisit

Establish which boundary refuses access immediately after the canonical lock commits, including when
delivery to Access or an RP is delayed. Review already-issued browser sessions and API tokens,
delayed delivery after restore, and Support's acknowledgement of success against durable
revocations. A related historical item covers the pre-suspension token and restore ordering in the
former OP path.
[Restore and pending invalidation](2026-10-22-pre-stop-jwt-accepted-after-operator-restore.md) ·
[Session management checklist](../checklists/session-management.md)

## 2026-11-20 review follow-up

Static review of `e616456d9cda9fbe525b602c53b429a3595d0f72` with local changes. Deployment reachability, runtime exploitation and remediation were unverified.

### Existing Base sessions after administrative lock

High priority, low difficulty with an existing valid session. Base can still read the locked account holder’s own registered email list while revocation is pending. Check canonical lock state and the token validity cutoff in the protected request path. [administrative_access_lock.rb](../../app/services/administrative_access_lock.rb). [base_zenith_identity_resolver.rb](../../app/resolvers/base_zenith_identity_resolver.rb). [emails_controller.rb](../../app/controllers/base/app/identity/emails_controller.rb).

## 2026-11-23 implementation disposition

Base identity resolution now denies a canonical actor whose administrative lock is active or
whose token predates the validity cutoff. The Tech capability token path applies the same
canonical-state and cutoff check. Focused RuboCop passed; the Rails regression tests are blocked
before execution by the missing configured PostgreSQL socket. This does not verify stop delivery
to Access or other RPs.
