# Secret sign-in attempt limit enables targeted lockout

Status: Wrong-secret attempt boundaries and acceptance of the correct Secret after six failed comparisons pass in the 219-run focused suite (2026-11-24). Repository-wide verification remains open: the Rails suite was interrupted at 4,504 runs, 21,282 assertions, 34 failures, and 1,501 errors; RuboCop reports 59 repository offenses and direct Brakeman reports four weak `Unscoped Find` warnings.

## Observation

`ClientAuthenticationProofCommitter.authenticate_secret!`
(`app/operations/client_authentication_proof_committer.rb`) handles the `secret_authentication`
operation that Visa sends through `POST /api/v0/client_authentication_proofs`. The order is:

1. Resolve the client from the submitted email or telephone identifier
   (`ClientSecretIdentityResolverQuery`).
2. Increment the account-scoped counter
   `base_app:secret_authentication:client:<id>` (`secret_attempt_allowed?`), limited to
   `SECRET_ACCOUNT_LIMIT = 5` per `SECRET_ACCOUNT_WINDOW = 1.minute`.
3. Refuse without comparing the secret when the counter exceeds the limit.
4. Otherwise compare the secret against active credentials.

The counter is incremented before the secret is compared, so wrong secrets consume the same budget
as the owner's correct secret.

## Risk

Anyone who knows a client's verified email address or telephone number can submit six arbitrary
secrets per minute and keep that client's secret sign-in refused for as long as the requests
continue. This is a targeted denial of service, not an account takeover: secrets are 32-character
`SecureRandom.base58` values, so guessing remains infeasible.

Counting failed attempts against the account is correct for guessing resistance, so the lockout
cannot be removed by simply skipping failed attempts.

## Options to evaluate when selected

- Keep the account-scoped budget but put request-origin limits (IP, device or ceremony) and
  Turnstile in front of it at the Visa entry, so a single source cannot exhaust another client's
  budget. This depends on Visa, which is outside this repository.
- Count only failed comparisons per account and let a correct secret pass while the account
  budget is exhausted. Assess whether this weakens guessing resistance; at the current secret
  entropy it likely does not, but the decision needs an explicit rationale.
- Decide whether lockout events are observable to operators and to the client, consistent with
  `adr/application-logging-boundary.md`.

## Verification when implemented

- Boundary tests for the per-account budget below, at and above five attempts within one minute,
  and after the window expires.
- A test showing whether the owner's correct secret is accepted while an attacker's failures are
  being counted, according to the selected option.

## Context

Source inspected on 2026-11-22 at commit `ee7adee90d120666a83dc8d20065fa5b27773aa0`. The
observation reflects pre-existing uncommitted changes: `client_authentication_proof_committer.rb`
and `client_secret_credential.rb` were modified and `client_secret_identity_resolver_query.rb` was
untracked. Read-only inspection; no tests were run.

## 2026-11-23 implementation disposition

The account failure counter now increments only after available credentials fail comparison, so a
correct secret can still authenticate during unrelated wrong-secret attempts. The existing
request-origin controls remain in place. Boundary tests were added; focused RuboCop passed for the
task-owned operation and tests. Minitest is blocked before execution by the missing configured
PostgreSQL socket.
