# Reusable MSK module does not enforce client authentication or TLS-only operation

- **ID:** SEC-2026-11-29-10
- **Title:** Environment-agnostic streaming module permits unauthenticated and plaintext clients
- **Classification:** Security Requirement Gap
- **Status:** Open
- **Severity:** Medium
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-12.3.1 and v5.0.0-8.2.1.
- NIST SP 800-207, separate authentication/authorization and no trust based only on network
  location.
- AWS official
  [MSK client authentication](https://docs.aws.amazon.com/msk/latest/developerguide/msk-authentication.html)
  and Kafka ACL guidance.
- Accepted module-reuse decision: `adr/fakecloud-podman-staging-environment.md:57-60`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `terraform/modules/streaming/main.tf:24-47` declares encryption in transit but no
  `client_authentication` block.
- `terraform/modules/streaming/variables.tf:31-34` permits `TLS`, `TLS_PLAINTEXT` and `PLAINTEXT`
  without validation.
- Production restriction appears only as prose beside the development plaintext selection in
  `terraform/environments/development/main.tf:57-60`.
- `docs/operations/aws-production-service-inventory.md:239-245` records no active Kafka client or
  established launch requirement; local development has no broker.

## Description

If the module is applied to a reachable real cluster, encryption configuration alone does not
establish caller identity. Permitting plaintext can also expose traffic confidentiality and
integrity. This is a future real-AWS design gap, not an active deployed-cluster finding.

## Root Cause

Development-only plaintext and absent authentication are encoded in an environment-agnostic module,
while production safety depends on comments and caller discipline.

## Preconditions

The module is applied to real AWS with network rules admitting clients and no effective external
client-authentication layer. Effective security groups and IAM were not inspected.

## Impact

A network-reachable unauthenticated actor could access Kafka APIs if effective authentication
remains open; selecting plaintext additionally permits network observation or modification.

## Likelihood

Unverified because no real cluster or launch requirement exists. Impact is conditional on reuse.

## Remediation

Make the real-cloud contract TLS-only and select explicit client authentication such as MSK IAM,
with Kafka ACLs and scoped security groups. Isolate emulator plaintext in a development-only module
or validated environment input.

## Acceptance Criteria

Real-cloud plans reject plaintext and missing authentication. In an authorized test environment,
unauthenticated/plaintext connections fail while an authorized principal succeeds over TLS. TLS
bootstrap output is nonempty and plaintext bootstrap output is empty.

## Regression Tests

- Static Terraform tests reject all non-TLS modes and missing client authentication for real cloud.
- Authorized integration tests cover refused anonymous/plaintext and accepted authenticated TLS.
- Verify intended topic ACLs and security-group sources independently.
