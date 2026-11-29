# First-party authority clients buffer unbounded response bodies

- **ID:** SEC-2026-11-29-03
- **Title:** Authority relay clients have timeouts but no response-byte limits
- **Classification:** Architectural Weakness
- **Status:** Open
- **Severity:** Low
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-15.2.2 and v5.0.0-16.5.2.
- OWASP API Security Top 10 2023: API4 and API10.
- MITRE CWE-770: Allocation of Resources Without Limits or Throttling.
- Existing `OidcOpJwksClient` buffering is a separate path in
  `docs/backlog/2026-11-22-security-audit-low-findings.md`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `app/adapters/avatar_authority_client.rb:78-85` returns the complete selected-image body;
  `app/adapters/avatar_authority_client.rb:171-182` parses complete JSON without a byte cap.
- `app/adapters/membership_authority_client.rb:60-70`,
  `app/adapters/org_admin_authority_client.rb:72-82` and
  `app/adapters/tech_capability_client.rb:28-33` likewise consume complete responses.
- These callers have open/read timeouts but no streamed size enforcement.
- `test/adapters/domain_authority_protocol_test.rb:111-145` validates JSON shape, not size limits.

## Description

A compromised or misconfigured first-party authority can return an unexpectedly large body. An
authenticated relay request makes its worker buffer that response and, for JSON, allocate the parsed
object graph. Timeouts bound waiting, not memory or parse work.

## Root Cause

The shared outbound builder requires timeouts but not caller-specific byte limits, and these callers
do not add their own streamed cap.

## Preconditions

A first-party authority is compromised, misconfigured or returns an excessive response to a relay
request. No malicious provider behavior was observed.

## Impact

Per-worker memory and CPU exhaustion can reduce availability; selected-image bytes may also be
relayed to a browser before an application-level size decision.

## Likelihood

Conditional on authority behavior. Static code confirms the missing bound, but saturation was not
measured.

## Remediation

Require per-caller streamed limits through `request.options.on_data`, aborting at the first excess
chunk. Align the selected-image cap with the 5 MiB upload contract and justify separate JSON caps.
Return the existing dependency-unavailable outcome without parsing or relaying overflow.

## Acceptance Criteria

Responses at each cap succeed; the next byte produces the typed dependency outcome. Oversize data is
neither parsed nor sent downstream, and existing timeouts remain effective.

## Regression Tests

- Feed every client chunked bodies at cap − 1, cap and cap + 1.
- Cover selected-image and JSON responses.
- Assert parsing and downstream delivery do not occur after overflow.
