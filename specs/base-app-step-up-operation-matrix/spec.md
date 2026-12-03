# Base App Step-Up operation matrix

Status: implementing. The owner approved scope and acceptance on 2026-11-29.

Base App decides Step-Up for every authenticated App operation from one declared matrix of account
state and operation class. The verification page states what the user is about to do, and cancelling
returns to where the user came from. This change follows the
[first Step-Up method specification](../base-app-first-step-up-method/spec.md) and the
[Step-Up purpose and session replacement specification](../base-app-step-up-session-rotation/spec.md).
It supersedes only the telephone-inventory clause of that specification's `AC-1`. Investigation
notes are in the
[2026-11-29 browser investigation record](../../evidence/2026-11-29-step-up-browser-investigation-R7G3.md).

## Purpose

Today the Step-Up decision is spread across controller-local `require_step_up!` calls. Some
sensitive pages, such as the email and telephone lists, need no Step-Up. A client whose only method
is unusable cannot complete Step-Up or add another method. The verification page offers a fixed
cancel destination and generic copy for several operations. The owner decided that:

- First-method eligibility keeps the existing credential-history rule (option A). In addition, a
  client cannot remove its last remaining Step-Up method, so ordinary self-service cannot reach a
  zero-method state.
- Viewing the email, telephone and Secret lists or any of their records requires Step-Up. These
  pages must never render without current Step-Up evidence.
- Email, telephone, TOTP, passkey and Secret management follows one Rails resource shape: index,
  new/create, show, edit/update and destroy pages.
- Ending any session other than the current one requires Step-Up.

## Definitions

Account state, evaluated for the signed-in Normal-mode App client:

- **S1 configured**: at least one usable Step-Up method (verified email, passkey or TOTP).
- **S2 first-method eligible**: no method, and `StepUpBootstrapEligibilityQuery` allows first
  registration (no current method and no credential history).
- **S3 recovery required**: no method and not eligible, because a method existed before and was
  removed, revoked or released outside ordinary self-service.

Operation class:

- **C1 always Step-Up**: other-session end (one or all), birthdate view, every view of the email,
  telephone and Secret lists and records, editing or removing an existing method, Secret operations,
  withdrawal, avatar ownership transfer.
- **C2 first-method exempt**: adding an email, passkey or TOTP. S1 requires Step-Up. S2 goes to
  first registration. S3 is refused with recovery guidance.
- **C3 no Step-Up**: viewing the current session list, the identity hub, the dashboard and other
  pages that disclose no contact or credential data.

## Scope

In scope, Base App (Governance) only:

- One declared classification for every authenticated App controller action, enforced through the
  existing `VerificationStepUpGuard` declaration (`step_up only:, scope:, bootstrap:`) and checked
  against the routes by a static test.
- Step-Up for every email, telephone and Secret list and record view, and declaration-based Step-Up
  for ending other sessions.
- A conventional Rails resource page set for each credential kind (index, new, show, edit, destroy).
  The pages use the shared list layout (back link, add action, table) and shared form and detail
  components. An operation that has no working flow yet renders an explicit "currently unavailable"
  page; it never links to a refusing destination.
- Refusal to remove the last remaining Step-Up method.
- The verification page (`GET /verification`): purpose copy per scope, a validated cancel target,
  and S2/S3 guidance.
- Matrix-driven tests covering state, session evidence and endpoint.

Out of scope:

- Re-enabling second and later email or TOTP additions in Access (`unavailable_ceremonies`). Until
  then, C2 additions in S1 show that adding is unavailable; this is a separate decision.
- Telephone addition, Org, Com, Advanced-mode policy and the account recovery procedure itself. S3
  only points to the existing support route.
- Access/OP ceremonies, the 300-second evidence lifetime and its session-wide reuse
  ([passkey addition specification](../base-app-passkey-addition/spec.md) `AC-12`).

## Acceptance

- AC-1: Every routed, authenticated Base App controller action has exactly one class (C1, C2 or C3)
  and, for C1 and C2, a scope from `StepUpScopeCatalog`. A static test fails when a routed action is
  unclassified or uses a scope missing from the catalog.
- AC-2: Without current Step-Up evidence, a document request to any C1 action redirects to
  `/verification` with the validated return target. A non-document request receives the existing 401
  Step-Up challenge. With current evidence, the action proceeds. This includes
  `GET /identity/emails`, `GET /identity/telephones`, `GET /identity/secrets`, every show and edit
  page of those resources, and ending one or all other sessions. A request test asserts that none of
  these pages returns their contact or credential data without current evidence. Viewing the current
  session list stays C3.
- AC-3: For a C2 addition, S1 requires Step-Up, S2 proceeds to first registration without Step-Up,
  and S3 is refused with recovery guidance. No addition in S3 writes a credential.
- AC-4: Removing or releasing a passkey, verified email or TOTP is refused when it is the client's
  last usable Step-Up method. The refusal leaves all credentials unchanged, and the page tells the
  user to add another method first. The final write rechecks the count under the client lock, so
  concurrent removals cannot both succeed.
- AC-5: The verification page shows title and description copy specific to the requested scope for
  every C1 and C2 scope. A test fails if any catalog scope falls back to the generic copy. Copy
  describes the user's task, not internals (`DESIGN.md`).
- AC-6: The verification page cancel action returns to a validated same-origin relative
  `cancel_target` supplied by the originating page. If that target is absent, invalid, or itself
  requires Step-Up without current evidence, cancel returns to `/identity`. Starting Step-Up
  (`POST /verification`) is not affected by cancel and creates no state on cancel.
- AC-7: When a C1 or C2 request reaches the verification page in S2, the page offers the existing
  first-method chooser. In S3 it shows recovery guidance and no Step-Up start. In S1 it shows the
  ordinary continue action.
- AC-8: A request refused by Step-Up is never replayed automatically after verification. The user
  returns to the originating page and repeats the operation.
- AC-9: Matrix tests cover S1, S2 and S3 against session evidence states (current, absent, expired,
  standby or ineligible authentication context) for every C1 and C2 action. Expected outcomes derive
  from the declared classification, not from per-test literals.
- AC-10: Existing authentication, authorization, CSRF, target validation, rate limits and audit
  records keep their order and behavior. No new request state lives outside the request.
- AC-11: Each credential kind (email, telephone, TOTP, passkey, Secret) exposes the conventional
  resource routes and pages: `index`, `new`/`create`, `show`, `edit`/`update` and `destroy`, under
  `/identity/<kind>`, with RESTful path helpers. The pages share one list layout (back link, add
  action, table), one detail layout and one form layout, built from the existing UI primitives.
  Where a mutation has no working flow, its page states that the operation is unavailable and offers
  the back link. The list does not show an add action that leads to such a page.

## AC-9 reachability in the current implementation

- **Avatar ownership transfer.** The public create, accept and cancel actions require owner
  authority before any write.
  [`with_owner_step_up`](../../app/controllers/concerns/avatar_authority_api_endpoint.rb) raises
  `AccessOpDataUnavailableError` on this path, and the
  [transfer controller](../../app/controllers/base/app/api/v0/avatar/avatar_ownership_transfers_controller.rb)
  returns HTTP 503.
  [The request matrix](../../test/integration/step_up_required_response_shape_test.rb) covers S1, S2
  and S3 with absent, expired and current evidence. It verifies that current evidence opens the C1
  birthdate page in the same session, that transfer counts are stable and that the accept and cancel
  targets stay pending. A successful transfer requires a working owner-authority path and is
  unreachable through these routes today.
- **Base App `standby`.** The [RP callback committer](../../app/operations/rp_callback_committer.rb)
  records `normal` authentication evidence. The
  [evidence model](../../app/models/rp_base_app_session_authentication_evidence.rb) and the
  [database check constraint](../../db/rp_base_app_migrate/20261114133201_create_rp_front_channel_authentication_state.rb)
  admit only `normal`. The
  [session authenticator](../../app/services/base_rp_session_authenticator.rb) also requires
  `normal` stored evidence. The
  [committer test](../../test/operations/rp_callback_committer_test.rb) verifies that both model
  validation and the database refuse `standby`. The
  [resolver test](../../test/resolvers/step_up_evidence_resolver_test.rb) supplies `standby`
  directly to verify that even current Step-Up evidence is refused in that context. The resolver
  test exercises the ineligible context independently of the Base App request matrix because a
  persisted Base App `standby` session is unreachable.

## Risks and decisions

- Option A keeps S3 reachable through revocation, release or administrative action. AC-4 only closes
  the self-service path; S3 users depend on the existing support route.
- Requiring Step-Up for the email list means a client whose only method is email sees the
  verification page before the list. This is intended.
- `docs/security/step-up-operation-inventory.md` and `docs/checklists/` must describe the new
  classification when the change is verified.

## Verification

- Controller and integration tests for AC-2 to AC-8 through public routes.
- The static classification test for AC-1 and the matrix test for AC-9.
- `bin/rubocop`, `bundle exec erb_lint --lint-all`, `bun run check`, and `bin/brakeman` on the
  touched code.
- A browser check on the development host with an email-only client (S1). An S2 client is checked
  where one can be created. Record results in `evidence/`.
