# App NORMAL Sign-In and Removal Guard

Status: verified for the targeted Rails and RuboCop suites

The APP identifier-first passkey flow selects an Identity by a verified, effective email or
telephone and only accepts a passkey owned by that Identity. A contact is eligible only at
`VERIFIED`, with a finalized, unreleased binding and a discard deadline after the decision time.
`VERIFIED_WITH_SIGN_UP` does not qualify. This narrows the removal contract in
[Base App Passkey Management](../base-app-passkey-addition/spec.md) for NORMAL.

- AC-1: Email and telephone each resolve an eligible Identity. The selected Identity can
  authenticate with its own passkey but not another Identity's passkey.
- AC-2: Existing Google and Apple links can provide social authentication for NORMAL with neither
  contact. Passkey registration remains permitted without contacts.
- AC-3: After a NORMAL email, telephone, or passkey removal, at least one persistent sign-in method
  must remain usable. A passkey counts only with an eligible email or telephone and a credential
  record usable by Access. Secret never counts for the removal decision. An active social unlink
  cannot leave a passkey with no eligible contact or Secret as the only alternative.
- AC-4: Passkey removal retains the existing recent social authentication and TOTP step-up checks.
  Step-up uses its own credential eligibility rules.

UI changes, ADVANCED eligibility or fallback, contact addition, and changes to which
credential-removal endpoints are available are excluded.

See the [verification evidence](../../evidence/2026-11-30-app-normal-sign-in-removal-guard-N1A2.md)
for coverage and limits.
