# Selected Security Audit Remediations

Status: implementing; the 219-run focused regression suite passes, while the full repository test/security gates and production middleware construction remain open (2026-11-24).

## Purpose

Close the selected observability, middleware, request-limit, authentication, and logout findings
listed in the referenced `docs/backlog/` entries. Preserve each surface boundary and existing
external contract while preventing sensitive diagnostic disclosure, untrusted forwarding-header
use, unbounded request work, and continued access after an administrative lock.

## Scope

- Observability redaction for Sentry and OpenTelemetry, including delivery of scrubbed spans to the
  configured OTLP exporter.
- Forwarded-header admission order, Jump return verification and JWKS refresh protection, and
  availability/rate-limit enforcement for the identified API controllers.
- Administrative lock enforcement on Base authenticated requests, a five-failure TOTP revocation
  limit, secret sign-in failure accounting, and safe Visa-led logout cleanup.
- Separation of the browser RP session credential from the internal API token's session reference,
  only if existing schema and service contracts permit it without a migration or external change.

## Exclusions

- Puma and unrelated management-tool changes, category-4 items such as
  `RISK_ENFORCEMENT_DISABLED`, and any other finding not explicitly named above.
- Changes to Access or Visa, production operations, destructive migrations, and changes to public
  routes or persistent data shapes.
- If item 10 requires a database schema migration or a contract change in another service, stop
  that item before implementation and present a concrete migration and impact plan.

## Acceptance

- AC-1: Sentry redacts normalized sensitive headers and values from request data, exceptions,
  messages, contexts, and transactions; the shared key policy covers the sensitive names listed in
  the selected redaction backlog.
- AC-2: OpenTelemetry scrubs spans before they freeze, including events and modern semantic
  convention attributes, then passes only scrubbed spans to the configured OTLP exporter.
- AC-3: Untrusted peers cannot supply forwarded client or scheme headers to downstream middleware;
  trusted-peer behavior and outermost middleware order are verified.
- AC-4: Jump return verification runs after the required request counter; unknown key identifiers
  cannot trigger unbounded refetches or evict a still-valid JWKS cache entry.
- AC-5: Every identified ActionController::API endpoint observes its surface FQDN availability
  gate, and each endpoint without an existing explicit limit receives one.
- AC-6: A canonical actor under administrative access lock, or with a token issued before the
  lock's validity cutoff, cannot use an existing Base RP session or API token.
- AC-7: TOTP credentials remain active after four consecutive failures, are revoked on the fifth,
  and remain unusable after a sixth attempt; successful verification resets consecutive failures.
- AC-8: Invalid secret comparisons remain bounded without allowing failures from one requester to
  deny a correct secret indefinitely; a correct secret is accepted during unrelated failed
  attempts according to the selected account-budget policy.
- AC-9: Confirmed Visa logout clears local cookies and encrypted Inertia history when no newer
  login exists, while a stale completion cannot clear a newer login established in another tab.
- AC-10: The internal API token identifies an active RP session without carrying its browser
  credential. Both Base realms retain live-session and revocation checks. If this cannot be done
  without a schema migration or external contract change, provide the migration and impact plan and
  leave item 10 unimplemented.

## Verification

Run focused Minitest coverage for each batch and `bin/rubocop` after each batch. Verify middleware
construction by running `bin/rails middleware` in the applicable environments and record that
observation as evidence rather than adding an environment-construction test. At final closure, run
the focused regression guards and `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error`.
Record any blocked or unverified criterion without implying deployment verification.

## Source records

- `docs/backlog/2026-11-22-security-audit-sentry-and-observability-redaction.md`
- `docs/backlog/2026-11-22-security-audit-opentelemetry-span-scrubbing.md`
- `docs/backlog/2026-11-22-security-audit-trusted-forwarded-headers-client-ip.md`
- `docs/backlog/2026-11-23-middleware-ordering-and-security-audit.md`
- `docs/backlog/2026-11-22-security-audit-jump-rt-jwks-refetch-and-rate-limit-order.md`
- `docs/backlog/2026-11-22-security-audit-api-fqdn-gate-and-rate-limits.md`
- `docs/backlog/2026-11-18-administrative-lock-session-revocation.md`
- `docs/backlog/2026-11-18-base-session-credential-separation.md`
- `docs/backlog/2026-11-22-security-audit-visa-logout-inertia-history-cleanup.md`
- `docs/backlog/2026-11-22-step-up-totp-failure-limit.md`
- `docs/backlog/2026-11-22-secret-sign-in-attempt-limit-lockout.md`
