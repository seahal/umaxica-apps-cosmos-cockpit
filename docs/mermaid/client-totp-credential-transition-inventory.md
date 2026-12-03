# Client TOTP Credential Failure Transition Inventory

Governance owns the Client TOTP credential status and consecutive failure count. The
database row is authoritative. Access owns ceremony execution and calls the signed
Governance proof API for App Step-Up verification.

| From | To | Condition and write |
| --- | --- | --- |
| New | Active, count 0 | `ClientTotpCredential.create_for_user!` creates an active credential under the Client slot lock. |
| Active, count 0–3 | Active, count + 1 | `ClientAuthenticationProofCommitter.verify_step_up_totp!` locks the credential; an invalid code calls `record_totp_failure!`. |
| Active, count 4 | Revoked, count 5 | The fifth consecutive invalid code calls `record_totp_failure!` under the credential row lock. Counter and terminal status commit together. |
| Active, count 0–4 | Active, count 0 | A valid, non-replayed code calls `record_totp_success!` under the credential row lock. |
| Active, persisted count 5–100 | Revoked, count 5 | A verification request after the runtime threshold change calls `record_totp_failure!` before code verification, preserving the new cutoff without rewriting rows at deploy time. |
| Revoked | Revoked | Later invalid or correct codes are refused; the terminal status and failure count do not change. |

The runtime writer caps counts at five. The existing PostgreSQL storage check remains
0..100 for persisted-row compatibility; no schema migration or counter rewrite is part
of the accepted threshold amendment. Revocation is terminal, and recovery requires a new
credential through an owner-approved enrollment path.
