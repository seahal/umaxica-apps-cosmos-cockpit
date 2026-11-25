# Exit portal implementation plan

Status: proposed. Feature implementation is paused. The existing working-tree changes are
incomplete, and production enablement is outside this plan's execution scope.

The initial release covers Client withdrawal on app. Org shares eligible building blocks once its
Operator data shape and permitted actions are approved. Com stays outside scope. The
[original requirements](sources/exit-withdrawal-original-spec.md) and
[confirmed handoff decisions](sources/codex-exit-withdrawal-prompt.md) define acceptance. The
handoff takes precedence where they differ.

## Exit session and reauthentication policy

- For the initial release, an Exit App session expires 15 minutes after issuance or at the
  withdrawal access deadline, whichever comes first. Exit enforces expiry server-side.
- Before committing recovery or early termination, require fresh reauthentication through Auth
  for that specific action. Exit verifies and consumes a one-time proof bound to the requested
  action and the current withdrawal confirmation. The proof used to sign in to Exit is insufficient
  for either action.

## Decisions required before the proof implementation

| Decision | Proposed contract and acceptance |
| --- | --- |
| Ownership and assurance | Access performs user-verified passkey authentication on the credential's existing RP host and owns ceremony rate limits. Cockpit verifies the resulting assertion and owns portal authorization. Confirm accepted methods and assurance for initial login and for the fresh Auth reauthentication required for recovery and early termination. Keep email OTP closed until Access and the owner approve assurance, eligibility, delivery and replay rules. |
| Restart from another device | Exit starts an anonymous, short-lived, browser-bound request with an opaque identifier. After authentication, resolve the principal and current confirmation on the Cockpit writer. Approve whether a second server-side binding step is needed to produce the final proof for the exact confirmation. If the original browser already has a withdrawal handle, verify it against the authenticated principal. Missing, active, expired and mismatched cases use the same public failure response. |
| Wire shape | Agree on version, issuer, audience, purpose, assurance, realm, stable principal reference, exact withdrawal confirmation, request identifier, proof identifier, authenticated-at and expiry. Establish which component supplies and verifies each field. Review exact before/after API and persistence examples separately before editing the wire contract. Evaluate reuse of the existing signed authentication-proof transport and receipt mechanism without widening ordinary sign-in or step-up purposes. |
| Trust and time | Agree on signature algorithms, configured trusted issuers and keys, rotation and revocation behavior, short challenge and proof TTLs, skew policy, and failure behavior if key or database dependencies are unavailable. Use fixed configured origins and a fixed browser return location. Keep raw proof, request secrets and portal tokens out of URLs, referrers and logs. |
| Consumption and retries | Separate authenticated server-to-server delivery from browser completion. Bind completion to the browser's host-only request credential. On the writer under the Client lock, check that the exact confirmation is current and within its deadline, consume once, and persist the session atomically. Set the fresh portal cookie after commit. Duplicate delivery may be acknowledged only for identical proof; a duplicate completion never issues another credential. If the response is lost after consumption, start a fresh proof with generic UX. |
| Assisted access | Agree on the support owner, instructions, identity checks and escalation for people with no usable passkey. Decide whether any cohort cannot safely enter self-service withdrawal until that route exists. Do not authorize access from contact-address matching alone. |

The [Access proof contract draft](../../docs/security/exit-access-proof-contract.md) records the
service boundary. Access owns changes in its repository. Visa owns OP changes required to apply the
authentication-stop events. Cockpit owns the withdrawal and RP request boundaries.

## Implementation sequence after the pause

1. Reconcile the working tree and test the three persistence migrations against the approved shape.
   Verify exact structure-dump changes and identify any legacy confirmed withdrawals that need an
   approved migration policy. Separate 744-hour portal access from deletion and preservation.
2. Verify app preparation, cancellation and idempotent confirmation. Keep preparation eligible for
   normal usage. Confirm under the Client lock after reading Avatar and transfer eligibility from
   their writers. Commit the snapshot and the authentication-stop event together. Verify immediate
   denial for normal browser and API traffic, verified-human frozen response, old callback denial,
   and retryable RP revocation. Before recovery restores access, prove that all old local RP
   sessions are ineligible.
3. Complete the independent Rails/ERB portal. Use host-only session cookies, the server-side
   expiry defined above, CSRF protection and fixed origins. Enforce separate
   decisions for status, recovery, termination, export and sign-out. Recovery remains restricted to
   self-withdrawal and preserves independent restrictions. Early termination ends access without
   promising deletion completion.
4. Wire the approved proof contract once both sides are ready. Verify replay, stale proof,
   cross-browser, cross-realm and cross-confirmation denial. Test both the post-withdrawal redirect
   and entry from a fresh browser. Verify that recovery and early termination each require a
   fresh proof for the specific action, and that Exit rejects sessions at the 15-minute cutoff
   or the withdrawal deadline, whichever comes first.
5. Verify export request deduplication, the encrypted JSON allowlist, retry and cleanup, and the
   publication and download checks. Keep files private to the exit controller. Check no-store,
   direct and Range requests at the deadline, and denial even when cleanup is delayed. Document
   the treatment of transfers admitted before the cutoff.
6. Run the original A–X acceptance cases at the public boundaries, including DB-clock timing,
   concurrency, fault injection for the handoff and worker, checks on retired paths and a browser
   test for host-only cookies, CSRF and navigation. Record runtime results separately from test
   declarations.

## Joint enablement for app

Keep public self-service confirmation closed during independent deployments and testing. Prepare
the Cockpit and Access components, migrations, endpoint trust, and edge configuration first.
Test the full path with an isolated account and separate browser against the same configuration that
will be enabled for users. Verify that DNS, TLS and proxy routing resolve the two canonical hosts
correctly and prevent authenticated response caching.

Deploy compatible code with public admission closed. Use one coordinated rollout decision to open
app exit login and app final confirmation. Enable and verify exit first within that rollout, then
open new confirmations only after the exit path is healthy. Fail closed for new confirmations
when the linked exit capability is unavailable. Approve the control and monitoring design before
implementation. All of the following conditions must hold before public admission opens.

- End-to-end signed proof works with live Access in a controlled environment. The expiry, key
  rotation, retry, binding and restored-account denial tests pass.
- Normal browser and API authority stops at confirmation. Delayed callbacks and refreshed
  credentials fail safely, and old sessions do not revive on recovery. Visa and Cockpit owners
  verify the stop-event contract and retry monitoring.
- An eligible user can sign in to exit in a fresh browser and complete status, authorized recovery
  or irreversible access termination, and export. The deadline and all destructive-action
  authorization cases pass. A–X results and any exceptions have explicit owner disposition.
- Support can handle loss of factors and portal outages. Operators can observe proof failure
  rates, queue backlog, revocation delay, and export generation without collecting credentials
  or personal data.
- Rehearse rollback. Close admission to new withdrawal confirmations first. Preserve confirmed
  withdrawals, clocks, and exit access for users already admitted. If exit itself must be
  suspended, follow the agreed incident and support procedure. Never automatically reopen normal
  access or extend a deadline.

Org remains closed for authenticated operations until its own authorization, persistence and
data-export approvals and acceptance tests are complete.
