# Step-Up Operation Inventory

> **Cosmos ownership amendment (2026-11-13, owner):** Access executes authentication ceremonies.
> Governance retains RP-local state, policy inputs, credential records and its Access handoff. It
> does not execute sign-in, sign-up, step-up, WebAuthn, TOTP or social authentication ceremonies.
> The matrices and verification results below describe the pre-split implementation and are
> historical. Current route behavior is summarized in [`Step-Up MFA Status`](step-up-mfa-status.md).

The current scope catalog is in `app/values/step_up_scope_catalog.rb`. Base App and Base Org start
reauthentication through Visa PAR and consume the signed result through the RP callback. Protected
in-request operations read current evidence from the RP session. A self-call receiver cannot read
this evidence. Credential inventory routes remain distinct from the Access ceremony. See
[Step-Up MFA Status](step-up-mfa-status.md) for the route contract.

## Base App credential and session operations

| Class | Operations                                                                                                                                                   | Requirement                                                                                                                                                                       |
| ----- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| C1    | Email, telephone and Secret index, detail and edit pages; other credential changes and removals; ending one or all other sessions; date of birth; withdrawal | Current session-wide Step-Up evidence. A document request goes to verification and a scripted request receives the Step-Up challenge.                                             |
| C2    | Passkey, email and TOTP additions                                                                                                                            | Existing methods require current evidence. Eligible first-method enrollment uses its existing ceremony. Clients without a usable method or eligibility receive recovery guidance. |
| C3    | Identity hub, current-session inventory, passkey list, TOTP list, Account Experience and Web Push settings                                                   | The signed-in session is sufficient.                                                                                                                                              |

Telephone writes and TOTP removals have no completed Base App write path. Email removal
(`settings_email`, [Base App Email Removal](../../specs/base-app-email-removal/spec.md)) rechecks
the live RP session and session-wide Step-Up evidence under the Client lock at commit, applies
`AuthMethodGuard.can_remove_email?`, and releases the binding with a `released` contact audit record
in the same transaction. Owner-bound ceremony completions continue to consume their own authority. A
challenged mutation requires a fresh user submission after verification.

Manual Secret management uses the existing Access Step-Up handoff and the
`settings_secret_credential` scope. Cockpit admits a specific operation and owned target, binds them
to the pending RP Step-Up, then verifies them against the live browser session at commit.
Session-wide view evidence alone cannot reserve, present, confirm, cancel, rename or revoke. A
corresponding completion receipt commits with the source mutation. Secret plaintext appears only in
the standalone non-cacheable presentation response. Reload or resubmission cannot recover it.
Passkey-derived and legacy reattempt flows remain outside this manual path.

An authenticated and authorized Avatar transfer request, acceptance, or cancellation returns `503`
when owner Step-Up authority is unavailable. Base App browser-session evidence cannot substitute for
that authority. The transfer is left unchanged.

## Base App social identity management

The `settings_social_unlink` scope accepts `/identity/social/google` and `/identity/social/apple` as
return targets. Provider details and the confirmation page require the current App RP session. An
unlink submission requires a CSRF token and routes to Step-Up when current evidence is missing. The
writer rechecks permitted evidence and session liveness under the RP locks, preserves a confirmed
sign-in alternative for active providers, and commits release and audit together. The resulting
provider detail shows the released binding as unlinked.
[Social identity management](../../specs/base-app-social-identity-management/spec.md) defines the
commit-time evidence and ownership requirements.

The `settings_social_link` scope uses the same provider return targets. The start POST requires
current Step-Up before issuing a session- and browser-bound attempt. Access verifies the provider in
a separate OAuth ceremony. The Base App confirmation POST consumes the verified candidate only for
the original live session and browser. It issues no new session or Step-Up evidence. Link controls
remain hidden pending cross-repository browser and provider sign-in verification.

## Historical requirement vocabulary (pre-split)

| Requirement              | Former contract                                                                                                                  | Deadline / binding                                                                                                                                                   | First registration                                                                      | Additional registration                                                                               | Unavailable method                                                                                    |
| ------------------------ | -------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| Normal step-up           | The operation's explicit scope, non-empty allowed methods, phishing-resistance and user-verification booleans, and a fresh event | 15 minutes; actor, resource, tenant, session and transaction bindings are checked at admission and mutation                                                          | Uses the separate `bootstrap` transaction only when the actor has no credential history | Uses `credential_registration` and an independent step-up where the operation requires it             | Recomputed from active credentials; no method is silently substituted                                 |
| Full reauthentication    | `purpose: reauthentication` and `full_reauthentication_required: true`; the event is not interchangeable with ordinary freshness | The same current actor/resource/tenant and session checks apply; a successful full reauthentication replaces the root token under the session-reset contract         | Never satisfied by registration evidence                                                | Never satisfied by registration evidence                                                              | Refuse and require the configured full ceremony                                                       |
| First authenticator      | `step_up_required: false`, `purpose: bootstrap`, explicit actor/session/transaction binding, and no freshness grant              | Issuance only: no Secret-established session, no emergency session, usable session, and `root_login_established_at` younger than 10 minutes; exact boundary is stale | `StepUpBootstrapEligibilityQuery` requires no credential history and `login_allowed?`   | Not eligible after credential history exists                                                          | Generic refusal with sign-in-again guidance when stale or ineligible                                  |
| Additional authenticator | `step_up_required: false`, `purpose: credential_registration`, explicit registration scope and method                            | The registration transaction is separate from the step-up event and cannot create freshness                                                                          | Not applicable                                                                          | The proposed credential must be verified in a new transaction before the protected operation proceeds | The caller must choose an active configured method; no registration evidence is promoted to authority |

All missing, invalid, contradictory, or legacy assurance-level requirements fail closed. Explicit
`false` is distinct from omission. A URL pattern validates only the stored destination and never
selects the requirement.

An ordinary disabled requirement is exactly `{ step_up_required: false }`: it rejects additional
properties even when their values are `nil` or `false`, and serializes back to that minimal shape.
The explicitly scoped `bootstrap` and `credential_registration` ceremonies retain their mandatory
bindings and Boolean flags. They remain separate from ordinary disabled requirements and never grant
step-up freshness.

## Historical operation matrix (pre-split)

The former Google and Apple link/unlink entry describes the Auth settings controllers removed in the
Cosmos split. The current Base App entry is described above.

| Surface | Actor / resource | Operation | Former caller and scope | Former protection | Target
evidence / behavior | Unavailable-method behavior | | --- | --- | --- | --- | --- | --- | | app |
Client / own identity | Google and Apple link or unlink |
`Auth::App::Settings::{Googles,Apples}Controller`, `social_link` / `social_unlink` | Step-up before
mutation | Normal step-up; provider identity itself is not evidence | Available methods are
recomputed and the operation is refused when none remain | | app | Client / own identity | Passkey
creation, update, removal | Base identity and passkey controllers, `settings_passkey` | Bootstrap
for the first credential; step-up for existing credentials | Registration and ordinary step-up
remain separate | Registration entry is available only through configured bootstrap rules; no
credential is silently selected | | app | Client / own identity | TOTP creation and removal | Base
TOTP controllers, `settings_totp` | Bootstrap for first TOTP; step-up for later changes | TOTP
enrollment does not grant step-up freshness | Only active app TOTP is offered and permanent
credential lock is respected | | app | Client / own identity | Email and telephone change or
removal | Base identity controllers, `settings_email` / `settings_telephone` | Step-up and contact
verification as applicable | Contact evidence remains bound to actor, candidate, flow and browser |
Delivery or verification failure is a real refusal; old binding remains effective |

| app | Client / own sessions | Revoke another session or all sessions | Base revocation controller,
`session_revoke_all` | Step-up | The protected mutation rechecks current session and target
ownership | No session mutation occurs without a current step-up | | app | Client / own account |
Withdrawal | Base withdrawal controller, `withdrawal` | Step-up and existing Action Policy | Current
account/resource policy is re-evaluated immediately before commit | Refuse; no partial withdrawal
state is created | | app | Client / own avatar | Avatar ownership transfer request, accept, cancel |
Base avatar transfer controller, `avatar_transfer_*` | Step-up per transition | Each transition has
its own scope and resource binding | Refuse the transition; do not reuse another transition's
proof | | app | Client / own Secret | Secret issuance and presentation | Base Secret controllers,
`settings_secret_credential` or `settings_passkey` | Existing explicit step-up and Secret-specific
rules | Secret management never treats Secret possession as step-up evidence | Secret session and
missing configured method remain distinct refusals | | com | Visitor / own identity | Passkey
creation, update and removal, email change, Secret removal | Base/Auth COM identity controllers |
Bootstrap for first eligible authenticator; normal step-up thereafter | COM method set excludes TOTP
and social scopes | No TOTP fallback; available COM methods are recomputed | | com | Visitor / own
sessions | Revoke another session or all sessions | Base COM revocation controller,
`session_revoke_all` | Step-up | Target session ownership is rechecked at mutation | Refuse without
revoking a session | | com | Visitor / own account | Withdrawal and birthdate-sensitive operations |
Base COM identity controllers, `withdrawal` / `settings_birthdate` | Existing step-up and Action
Policy | Current visitor/resource policy is evaluated again | Refuse with no partial mutation | |
org | Operator / own identity | Passkey creation, update, removal and email/telephone changes |
Base/Auth ORG identity controllers | Passkey-only bootstrap or normal step-up | Emergency sessions
cannot initiate or satisfy step-up | No email/TOTP substitute; emergency mode remains
unavailable | | org | Operator / own sessions | Revoke sessions | Base ORG revocation controller,
`session_revoke_all` | Step-up | Operator and selected session ownership are rechecked | Refuse with
no session mutation | | org | Operator / governed resource | Read IAM grant screen, grant or revoke
capability | `Base::Org::Iam::*`, `operator_capability` | Existing Action Policy plus Step-Up; the
read-only screen checks proof without taking a row lock, while mutations recheck under the owner
lock | The screen returns grantable capabilities only after proof succeeds; mutations re-evaluate
capability, tenant and target resource | Refuse without disclosing grant options or changing a
grant | | org | Operator / support resource | Read the session-revocation screen or revoke Client
sessions | `Base::Org::Support::Clients::*`, `support_session_revoke` | Existing support
authorization plus Step-Up; the read-only screen checks proof without taking a row lock, while the
mutation rechecks under the owner lock | The screen returns the active-session count only after
proof succeeds; the mutation rechecks target actor, tenant and sessions | Refuse without disclosing
the count or revoking the target | | org | Operator / enforcement case | Apply, approve, release and
appeal review | `Base::Org::Support::EnforcementCases::*`, `enforcement_case_*` | Existing
enforcement authorization plus step-up | Case, tenant and operator capability are re-evaluated |
Refuse without changing the case | | all | Current actor / current resource | Verification
receiver | `VerificationBase`, `BaseStepUpCompletion` | Requirement travels through admission, Auth,
result and final mutation | The current policy may strengthen the accepted snapshot; it may not be
weakened by an older one | Stale, future, revoked, incomplete or mixed evidence is refused and
requires a new ceremony |

Base App and Base Org authorize the owned passkey before protected management operations. Ordinary
RP step-up evidence belongs to the authenticated RP session. It is reusable until 300 seconds after
`auth_time`, with the deadline excluded. The evidence is neither consumed nor bound to an operation
or credential. Removing the authenticator used for step-up does not itself invalidate the evidence.
The owning operation still checks its target, authorization and live session. See the
[approved consolidation amendment](../../adr/authentication-security-cycle-consolidation-2026-10-15.md).

Base App settings enrollment and removal are tracked in the
[passkey management specification](../../specs/base-app-passkey-addition/spec.md).

For an app Email preference edit, the signed return path identifies an Email owned by the current
actor. The Step-Up transaction and the preference mutation both bind `resource_ref` to that Email's
public identifier. Unbound evidence and evidence for another Email do not authorize the edit. Email
registration and removal have their own existing requirements; this statement does not claim that
their separate target-binding work is complete.

The Base app TOTP detail page requires Step-Up bound to the owned TOTP credential before rename or
removal. Its signed return path is checked against the current actor before the target enters the
Step-Up transaction. A successful rename consumes that evidence and returns to the TOTP list. This
does not establish the separate credential-removal writer's complete audit or race contract.

## Scope and destination catalog

The current scope catalog is in `app/values/step_up_scope_catalog.rb`. The management destinations
for passkeys and TOTP are `/identity/passkeys` and `/identity/totps`; the catalog only checks that a
stored return target belongs to the scope. It does not decide allowed methods, assurance, actor,
resource, tenant, or reauthentication policy.

## Historical AAL removal ledger

The following paths were candidates in the pre-split AAL retirement audit. Some remain as owner-side
policy or record code; this preserved list is not a current file inventory:

```text
app/controllers/base/app/avatar_ownership_transfers_controller.rb
app/controllers/base/org/avatar_ownership_transfers_controller.rb
app/controllers/concerns/actor_support.rb
app/controllers/concerns/verification_base.rb
app/controllers/concerns/verification_step_up_guard.rb
app/models/actor/step_up.rb
app/models/client_step_up_ceremony_transaction.rb
app/models/client_token.rb
app/models/concerns/step_up_ceremony_transactionable.rb
app/models/operator_step_up_ceremony_transaction.rb
app/models/operator_token.rb
app/models/visitor_step_up_ceremony_transaction.rb
app/models/visitor_token.rb
app/operations/base_step_up_admission_issuer.rb
app/operations/identity_passkey_registration_final_committer.rb
app/operations/identity_step_up_ceremony_freshness_committer.rb
app/operations/identity_step_up_ceremony_grant_issuer.rb
app/operations/identity_totp_enrollment_final_committer.rb
app/operations/identity_totp_enrollment_issuer.rb
app/operations/identity_totp_enrollment_verification_committer.rb
app/queries/identity_totp_enrollment_query.rb
app/resolvers/step_up_resolver.rb
app/values/identity_step_up_ceremony_contract.rb
app/values/identity_step_up_ceremony_grant.rb
app/values/identity_step_up_ceremony_result.rb
app/values/step_up_requirement.rb
```

| Legacy AAL item                                                                | Treatment                                                                                                                                       | Removal condition                                                                                                                             |
| ------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| `required_aal` requirement input and transaction label                         | No authorization; an explicit non-`none` demand is rejected as an unsupported contract. The database label remains for migration compatibility. | Remove after all historical transaction rows and external compatibility fixtures are retired and the per-realm columns can be dropped safely. |
| `aal` verified-event label                                                     | No authorization; retained as a deprecated ceremony label while explicit UV, resistance, time and credential evidence are authoritative.        | Remove after the label ledger and signed legacy fixtures have no operational consumers.                                                       |
| `last_step_up_aal` token label                                                 | No resolver or policy read; retained only as a deprecated historical label during data migration.                                               | Remove after all root freshness rows carry the explicit evidence carrier and old tokens have naturally expired or been reissued.              |
| `SUPPORTED_AALS`, `aal_matches?`, `aal_rank`, `aal_supported?`, `achieved_aal` | Removed from runtime authorization APIs.                                                                                                        | No production references remain outside this ledger and deprecation comments.                                                                 |
| External OIDC `acr`                                                            | Preserved as an external authentication-context claim; it is not translated into the internal step-up policy.                                   | Only an explicitly accepted OIDC claims migration may change it.                                                                              |

## Historical delivered verification status

The operation matrix above records the delivered Phase 15–18 pre-split contract, not current
Governance behavior or an unfinished Governance target. Requirement construction is strict, is
carried through admission, Auth, result delivery and Base acceptance, and is rechecked against the
current actor, resource, tenant and session immediately before the protected mutation. Cancellation,
conflict, stale-result, continuation and method-choice paths are terminal or explicitly restarted;
they do not promote a redirect or return target to proof.

| Requirement                                                       | Source                         | Implementation boundary                                                                   | Verification                                                          | Status       |
| ----------------------------------------------------------------- | ------------------------------ | ----------------------------------------------------------------------------------------- | --------------------------------------------------------------------- | ------------ |
| Strict requirement and unsupported legacy demand refusal          | D-70, D-74                     | `StepUpRequirement`, resolver and wire contracts                                          | Phase 15 requirement and resolver tests                               | PASS         |
| One-event evidence and current-policy recheck                     | D-71, D-77                     | ceremony transaction, result handoff and Base freshness committer                         | Phase 15 freshness and Phase 17 continuation tests                    | PASS         |
| Bootstrap separation and no re-bootstrap after credential history | D-72                           | `BaseStepUpAdmissionIssuer`, bootstrap eligibility query                                  | Phase 15 and Phase 18 registration tests                              | PASS         |
| Terminal, cancellation and conflict transitions                   | D-73, D-79                     | `StepUpCeremonyTransactionable`, cancellation handoff and continuation controllers        | Phase 17 targeted run                                                 | PASS         |
| Per-operation method inventory and removal safety                 | D-74, T15                      | `AuthenticationCredentialInventory`, `AuthMethodGuard` and Base management boundaries     | Phase 22 inventory/guard run                                          | PASS         |
| Browser and deployment prerequisites                              | D-80/D-82 and rollout contract | Rails forgery protection, admission binding, FQDN/RP ID/Origin and provider configuration | Local integration and isolated DDL evidence; real-provider deployment | NOT VERIFIED |

The product-specific boundaries are informed by OWASP ASVS 5.0.0 verification areas for session,
authentication and access control, and by NIST SP 800-63B-4 §§3.1.2 and 4.3 for look-up secrets and
authentication intent. These citations are supporting references, not a claim of whole-system ASVS
or NIST conformance. See
[RFC 9700 §4.7.1](https://www.rfc-editor.org/rfc/rfc9700.html#section-4.7.1) and the
[OWASP CSRF guidance](https://cheatsheetseries.owasp.org/cheatsheets/Cross-Site_Request_Forgery_Prevention_Cheat_Sheet.html)
for the browser-bound admission threat model.

## Historical traceability status

| Requirement                                   | Source                    | Implementation                                              | Test evidence                                            | Status                                                           |
| --------------------------------------------- | ------------------------- | ----------------------------------------------------------- | -------------------------------------------------------- | ---------------------------------------------------------------- |
| Strict requirement and explicit booleans      | D-70, `StepUpRequirement` | `app/values/step_up_requirement.rb`                         | Requirement, resolver, admission and wire contract tests | PASS in Phase 15 targeted run                                    |
| One-event evidence and current-policy recheck | D-71                      | Ceremony transaction, result wire, Base freshness committer | Freshness, resolver, credential and policy-change tests  | PASS in Phase 15 targeted run                                    |
| Bootstrap separation                          | D-72                      | `BaseStepUpAdmissionIssuer`, bootstrap eligibility query    | Bootstrap admission and registration tests               | PASS for the existing issuance boundary; rechecked in Phase 15   |
| Terminal transaction transitions              | D-73                      | `StepUpCeremonyTransactionable`                             | Transition contract tests                                | PASS for the existing transition boundary; rechecked in Phase 15 |
| AAL retirement                                | D-74                      | AAL removal ledger and explicit requirement fields          | Legacy-label, signed-tampering and resolver tests        | PASS in Phase 15 targeted run                                    |
