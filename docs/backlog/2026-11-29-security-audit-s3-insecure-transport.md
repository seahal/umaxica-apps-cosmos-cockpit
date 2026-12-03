# S3 module blocks public access but does not deny insecure transport

- **ID:** SEC-2026-11-29-11
- **Title:** Object-storage policy lacks an `aws:SecureTransport` deny
- **Classification:** Security Requirement Gap
- **Status:** Open
- **Severity:** Low
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-12.3.1.
- AWS official
  [S3 security best practices](https://docs.aws.amazon.com/AmazonS3/latest/userguide/security-best-practices.html),
  including HTTPS-only bucket policies using `aws:SecureTransport`.
- Existing deployment verification remains in
  `docs/backlog/2026-11-18-browser-and-storage-deployment-controls.md`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `terraform/modules/object_storage/main.tf:18-40` creates the bucket, public-access block and
  versioning, but no bucket policy denying non-TLS requests.
- `adr/fakecloud-podman-staging-environment.md:57-60` intends unchanged production module reuse.
- `lib/object_storage_shrine_configuration.rb:126-143` correctly disallows a custom endpoint in the
  real-production tier and uses the normal AWS SDK path.
- `docs/operations/local-aws-fakecloud.md:229-235` states FakeCloud does not validate IAM or bucket
  policy behavior.

## Description

Public-access blocks do not enforce encrypted transport. An authorized principal, integration or
later client using HTTP could expose object payloads and request integrity to a network attacker.
The reviewed production SDK path is expected to use HTTPS, so current plaintext application traffic
is not alleged.

## Root Cause

Public accessibility and transport security are separate controls, but only the former is declared
in the reusable module.

## Preconditions

A principal is otherwise authorized and accesses the bucket over HTTP, or a future integration
permits such access. Effective deployed policies were not inspected.

## Impact

Potential confidentiality and integrity loss on the network path despite private bucket settings.

## Likelihood

Low for the reviewed SDK path; unverified for other principals and future integrations.

## Remediation

Attach a bucket policy denying requests where `aws:SecureTransport` is false, covering bucket and
object ARNs. Preserve private-object and CDN/OAC policy decisions separately.

## Acceptance Criteria

The policy covers both resource ARNs. In an authorized real-AWS test, an authorized HTTP request is
denied and equivalent HTTPS succeeds. CloudFront/OAC and signed-URL flows remain functional.

## Regression Tests

- Static policy test for both ARNs and the Boolean deny condition.
- Authorized real-AWS HTTP-versus-HTTPS test without collecting object contents.
- Regression checks for Shrine, CloudFront/OAC and signed URLs.
