# Base Display Snapshot

Base issues the read-only `__Secure-display-snapshot` projection. It carries only display choices.
It supplies no identity, authorization, consent, or notification state.

All three Base realms sign through `JitSecurityJwtKeyring` with the active Governance PS256 key. The
App and Org public JWKS already publish the matching key. Com has no public JWKS and remains
verifiable locally. There is no separate Snapshot keyset. The protected header must have exact type
`umaxica-display-snapshot+jwt`, PS256, and a valid kid. The payload must name the matching realm,
its canonical issuer (`https://www.umaxica.<realm>`), and audience
`urn:umaxica:display-snapshot-reader:<realm>`. The claim and display catalogs are closed and the
300-second expiry is exclusive.

Verification failures use presentation defaults. Valid request query overrides apply after
verification. Sharing signing material requires each token verifier to reject foreign protected
types before trusting claims. See the
[typing audit](../../evidence/2026-11-30-display-snapshot-shared-key-DSJ2.md) and
[rotation note](../runbooks/display-snapshot-key-rotation.md).
