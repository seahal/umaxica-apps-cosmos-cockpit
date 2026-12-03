# Development-only ORG Seed Operator (Bootstrap rebuild)

Status: Deferred for Entra bootstrap. The owner approved local provisioning of an ordinary
passkey Operator for the 2026-11-19 browser verification.

## Local browser verification

Governance provides the Rails task `development:org_passkey_seed`. It is available only when
Rails loads tasks in development and refuses execution unless it targets the local loopback
`development_org_zenith_db` database. No HTTP seed endpoint, capabilities, organization, or
membership are created.

From the verification browser, use two distinct discoverable ES256 credentials for the Auth
Org WebAuthn RP ID. Assign them the same random 32-byte WebAuthn user handle. Keep the private
keys in the browser's authenticator. Pipe one JSON object to the task on standard input with
the unpadded base64url `user_handle` and a `credentials` array of two objects, each containing
the base64url credential `id` and the base64url DER public key as `spki`. Run
`bin/rails development:org_passkey_seed` from the Governance checkout. The transaction creates
an ordinary ADVANCED Operator and registers both public keys through the audited credential
writer. Reusing a credential or user handle refuses the operation and leaves existing records
as they were. Use the ordinary sign-in procedure for session verification.

## Purpose

A development-only way to obtain the first ORG Operator session, so that a fresh development
database can be operated without an existing Operator and Passkey. Production and every deployed
environment must never reach it.

## Owner decisions carried over

- The existing Bootstrap code, routes, seeds and data may be removed and replaced rather than
  adapted; destructive changes are allowed (cycle decision D-122).
- Policy (cycle decision D-13): ORG only; development only, idempotent seed; Microsoft Entra
  `(tid, oid)` identity only; no Passkey; separate controllers and callback; development and test
  routes plus an independent refusal at finalization; no Flipper or `ENV` switch enables it; a
  dedicated authentication context; minimal authorization; no Bureau, Ownership or Membership is
  created; fail-closed invitations are kept.

## Review criteria (from the cycle's critical review, R-14)

- Enumerate what makes a runtime local-only, the authoritative signal, how it is provisioned, and
  verify it again independently at finalization; refuse when it is missing or unknown.
- A credential named "development only" is not proof: the repository uses one credentials set per
  Rails environment (D-15), so a deployment started with development settings would carry it.
- The Bootstrap context must survive root, grant, refresh and Access JWT claims and every
  authorization boundary; no omission may turn it into Normal.
- Do not widen existing Operator roles. Keep seed idempotency, callback identity verification and
  session authority separate. Normal Entra callbacks keep their Passkey stage. The seed refuses
  foreign ownership and stopped identities instead of rebinding or reactivating them.
- Seed and environment setup are verified by running them and recording the result in
  `evidence/`, never by Minitest or Vitest cases about environment construction.

## Facts when recorded (static reading of commit `6e4d70d0b`)

- Nothing of the rebuild is implemented.
- `AuthenticationContextValue` knows `normal` and `standby`; `from_claim` maps a **blank claim to
  Normal** and unknown values to `UNKNOWN` (`app/values/authentication_context_value.rb:107`); its
  permit logic recognizes only Normal and Standby.
- `bootstrap_handoff` is already an Admission purpose of the Re-verification path, so the new
  feature needs another name.

## Proposed design (draft, not reviewed)

1. **Name:** "Seed Operator"; context key `seed`.
2. **Discriminator:** all of the following, checked when routes are drawn **and** again at the
   final root-login commit: `Rails.env.development?`; a credential `seed_operator.enabled_secret`
   present only in the development credentials; and a loopback TCP peer (`request.remote_addr`,
   not `remote_ip`, with no forwarding headers). Missing or unknown → refuse. No Flipper or `ENV`
   switch. The loopback peer is chosen because neither the development credentials nor a
   `*.localhost` Host header proves locality; it fails closed behind any proxy. Residual risk: a
   process on the same machine of a deployment started in development mode could still reach it.
3. **Seed:** `db:seed` in development creates one Operator bound to the configured Entra
   `(tid, oid)`; idempotent; never rebinds or reactivates a stopped Operator.
4. **Entry:** the ordinary ORG OIDC sign-in with Entra; after the Entra callback, only an Operator
   flagged as the Seed Operator skips the Passkey stage, and only while the discriminator holds.
   The ordinary issuance boundary (Admission, browser binding, cooldown, session limit, fixation
   protection) applies; nothing records Passkey, MFA or Step-Up.
5. **Context:** root, grant, refresh and Access JWT carry `seed`; `from_claim` stops mapping a blank
   claim to Normal (blank → `UNKNOWN`, which permits nothing); every authorization entry point
   allow-lists `seed` for exactly the Seed screen and Sign Out; a static guard covers the policy
   entry points.
6. **Normal Operators:** the Entra callback gains no Passkey-skip branch for anyone else.

## Tests when selected

Forged Seed callback or context; missing or unknown discriminator at the route and at
finalization; a normal Operator's callback still requiring the Passkey; refresh keeping the `seed`
context; refusal of every non-allow-listed action; blank context claim refused. Seed idempotency is
run and recorded in `evidence/`.

## Dependencies

The cycle's Visa OP move (ORG realm) and Design D relays change the ORG sign-in path this design
attaches to; design against the code as it stands when the item is selected.

## Second passkey during normal Org sign-in

The development seed is separate from the production enrollment path.
D-132 requires two active passkeys for protected Org actions. An
authenticated Operator below that threshold can reach the Base identity
passkey list and the verification surface. Base currently exposes only
index and show for identity passkeys. The Access Org sign-in passkey
routes authenticate an existing credential. They do not enroll a
second one.

Define and verify the Access enrollment handoff before claiming that a
one-passkey Operator can complete Org onboarding. Preserve the D-132
gate. Test zero, one and two active credentials, and verify that a
revoked credential does not count. Browser acceptance should exercise
the enrollment with the same Operator and then reload a protected Base
page using the same RP session.

### Sign-out during enrollment

The Org application controller applies D-132 before the sign-out
controller runs. The second-passkey allowlist covers identity passkeys
and verification, and omits `base/org/sign_outs`. An advanced Operator
whose authenticated session has fewer than two active passkeys can
therefore hit the gate before sign-out starts. The successful Org
sign-out test is not evidence for this case.

Review a narrow exemption for sign-out initiation and completion
alongside the existing logout recovery review. Keep the existing
request authenticity and RP session checks on initiation. Verify that
cancellation preserves the original session and confirmation stops
only its root, while protected pages stay gated until the second
passkey is enrolled.
