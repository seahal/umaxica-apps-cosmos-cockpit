# Base App and Org browser verification of encrypted refresh storage

Run on 2026-11-21 JST against local development through the existing browser origins. Access HEAD
`140300f62` includes the refresh change `b6605615a`. Governance HEAD was `3b4fb32ef`.

The owner approved reconciling the Access App development migration ledger. The existing empty
table's columns, primary key, indexes, cascading foreign keys and checks matched the committed
migration. Rails recorded `20261120160300` on the development App writer. The existing table and its
data were preserved. Visa and Base readiness returned HTTP 200 for both realms.

| Realm | Live browser route                                                                                                                                                                                                                        | Governance writer result                                                                                                    |
| ----- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| App   | Owner's real browser. Passkey verification 303, Visa result 303, token endpoint challenge then 200, Base callback 303, authenticated dashboard.                                                                                           | One new row, associated Base session active, token unexpired, encrypted envelope differs from the value decrypted by Rails. |
| Org   | Real Chromium with a development-only virtual authenticator and two signed passkey records. Passkey verification 303, Visa result 303, token endpoint challenge then 200, Base callback 303, dashboard 200 and RP session cookie present. | One new row, associated Base session active, token unexpired, encrypted envelope differs from the value decrypted by Rails. |

An earlier Org browser run provisioned only public key records using the development seed task. The
assertion was refused and no Base session or refresh record was created. The successful run used the
existing Auth attestation verification and signed credential-record path. Synthetic Operators were
provisioned only in the local development database.

Periodic liveness checks still call `session_status`. No credential, session identifier or token
value was recorded here.
