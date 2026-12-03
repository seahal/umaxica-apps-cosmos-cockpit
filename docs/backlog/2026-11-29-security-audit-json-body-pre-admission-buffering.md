# JSON bodies are buffered before endpoint rate limits and tighter bounds

- **ID:** SEC-2026-11-29-02
- **Title:** Generic JSON buffering precedes request admission and the CSP JSON byte limit
- **Classification:** Vulnerability
- **Status:** Open
- **Severity:** Medium (CVSS-B 6.9;
  `CVSS:4.0/AV:N/AC:L/AT:N/PR:N/UI:N/VC:N/VI:N/VA:L/SC:N/SI:N/SA:N`)
- **Confidence:** Likely

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-15.2.2 and v5.0.0-2.4.1.
- OWASP WSTG 4.2: 4.7.16 and 4.10.7.
- OWASP API Security Top 10 2023: API4.
- MITRE CWE-770: Allocation of Resources Without Limits or Throttling.
- Related general review, not this concrete path:
  `docs/backlog/2026-11-23-middleware-ordering-and-security-audit.md`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `config/application.rb:146-150` installs `RequestBodySizeLimit` before controller callbacks.
- `lib/request_body_size_limit.rb:25-37` reads the JSON body before downstream invocation, and
  `lib/request_body_size_limit.rb:63-74` permits up to 1 MiB plus one byte.
- `app/controllers/concerns/csp_violation_report.rb:19-25` applies the 120/minute limiter only in
  the controller; `app/controllers/concerns/csp_violation_report.rb:59-65` performs the tighter 64
  KiB check after generic buffering.
- `test/controllers/csp_violation_reports_controller_test.rb:115-123` accepts `application/json`,
  while its oversize case at `:138-152` covers only `application/csp-report`.

## Description

An unauthenticated client can send chunked or declared JSON to a rate-limited endpoint. A worker and
approximately 1 MiB of buffered body memory are consumed before the IP limiter runs. For CSP's JSON
variant, the documented 64 KiB early-read bound is also bypassed by the generic 1 MiB allowance.

## Root Cause

The generic pre-parser middleware combines admission with full-body buffering, while request-rate
enforcement and tighter endpoint limits live downstream.

## Preconditions

The attacker can reach Rails and send slow or concurrent JSON bodies. Saturation and production edge
behavior were not measured.

## Impact

Memory, worker time and connection capacity can be consumed without first spending the intended
request quota, reducing availability for legitimate callers.

## Likelihood

Likely for a directly reachable endpoint. Edge rejection may reduce exposure but is unverified.

## Remediation

Enforce route-appropriate declared-length rejection and request admission before generic buffering,
preferably at an early route-aware Rack boundary and the edge. Preserve bounded chunked-body
handling without weakening the global 1 MiB maximum.

## Acceptance Criteria

A CSP JSON body at 64 KiB succeeds; 64 KiB + 1 is rejected without consuming the generic allowance.
Over-quota requests are refused before body consumption. Valid JSON and `application/csp-report`
requests retain their contracts.

## Regression Tests

- Instrument an input stream to assert bytes read and downstream invocation below, at and above both
  limits, with and without `Content-Length`.
- Add integration coverage for both accepted CSP media types.
- Prove rate-limit overflow is rejected before body reads and does not invoke the controller.
