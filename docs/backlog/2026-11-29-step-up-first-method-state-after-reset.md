# Verify Step-Up first-method states after a development data reset (2026-11-29)

Status: pending. Recorded at the owner's request; check after the development databases are reset.

## Observation on 2026-11-29

- The development Google-only client `4BXgjJEx-Q68ffZJ0rZsG` was asked for passkey Step-Up although
  the owner did not remember registering a passkey. The database held one active passkey created on
  2026-11-28 16:45:25 UTC, without a name, and no email or TOTP. The passkey was probably registered
  during the passkey enrollment cancel investigation, when the cancel path was broken. The
  registration flow asks for no name, so the passkey could not be recognised later.
- At the owner's request, that passkey and its credential record were deleted from the development
  database only. The client then had no Step-Up method.
- `StepUpBootstrapEligibilityQuery` still returned `false`, so the client is in S3 (recovery
  required), not S2. The passkey registration row in `ClientPasskeyAuditOutbox` (id 1) counts as
  credential history. This matches option A in
  [`specs/base-app-step-up-operation-matrix/spec.md`](../../specs/base-app-step-up-operation-matrix/spec.md).
- The audit row was kept. The owner decided not to edit this data further and to verify behavior on
  fresh data instead.

## Follow-up after the reset

Check in the browser on the development host, and record the results in `evidence/`:

1. A new Google-only client with no method reaches S2: a C1 or C2 operation shows the first-method
   chooser (spec `AC-7`), and the client can register an email, TOTP or passkey without Step-Up.
2. After that first registration, the client is S1 and Step-Up offers only methods the client
   actually has.
3. Removing the last remaining method is refused (spec `AC-4`).
4. A client that once had a method and lost it outside self-service reaches S3 and sees recovery
   guidance with no Step-Up start.
5. A cancelled passkey registration (both the Governance completion page and the Auth admission
   page) leaves no passkey and no audit history, so the client stays S2.

## Related questions

- Consider asking for a passkey name, or deriving one, at registration so users can recognise it.
- The development client `4BXgjJEx-Q68ffZJ0rZsG` stays in S3 until the reset; do not use it for S2
  checks.
