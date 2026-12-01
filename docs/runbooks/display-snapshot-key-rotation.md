# Display Snapshot signing and rotation

Use the [Governance JWT key rotation procedure](jwt-key-rotation.md). The Snapshot uses the existing
shared PS256 active kid, not a separate keyset. Keep previously published verification keys
available for the overlap required by that procedure. For Snapshot alone, the old key is still
needed for at least 300 seconds after the last signature by every issuer, in addition to respecting
JWKS cache overlap.

At one re-sign per five minutes per active browser, budget approximately `active browsers / 300` KMS
signing requests per second (about 100/s at 30,000 active browsers). This is a capacity estimate,
not an observed traffic rate. Current issuance is event-driven on relevant writes and session
changes, with a five-minute TTL and no periodic refresh timer. Allow for additional bursts from
settings writes and sign-ins.
