# Client exit transitions

Governance owns the Client exit session and export states in the app principal database.
Each credential or export belongs to one Client and one immutable withdrawal confirmation.
The Client row serializes withdrawal changes, session transitions and export publication on
the writer. Each transition uses the clock read after acquiring the lock.

## Sessions

| Transition | Writer | Conditions |
| --- | --- | --- |
| Create active | `ExitSessionIssuer.call` | The confirmation is current and the caller consumes its verified Access proof in the same transaction. Browser issuance stays inactive pending the Access proof contract. |
| Active to signed out | `ClientExitSession#sign_out!` | The session is authorized for its current confirmation. |
| Active to revoked | `ClientExitSession.revoke_for_confirmation!` | Recovery or early termination commits for the matching confirmation. |

The session expires at the earlier of 30 minutes after issuance and the immutable withdrawal
deadline. The authorization check enforces both limits independently of stored status.

## Exports

| Transition | Writer | Conditions |
| --- | --- | --- |
| Create requested | `ClientWithdrawalExportOperation.request!` | The session can request an export and the confirmation has no open export. |
| Requested to generating | `ClientWithdrawalExportOperation.generate!` | The persisted job candidate is still eligible. |
| Generating to ready | `ClientWithdrawalExportOperation.generate!` | The approval check runs again under lock and publication and encrypted file creation commit together. |
| Generating to failed | `ClientWithdrawalExportOperation.generate!` | The allowlisted contact count or serialized size exceeds the supported limit. |
| Requested, generating or ready to withdrawn | `ClientWithdrawalExportOperation` | Recovery, early termination or expiry ends eligibility. The same transaction removes any encrypted payload. |

The recurring worker scans persisted requests and unfinished generation on the writer. Requests
do not depend on successful queue insertion during the browser response. The worker also removes
expired encrypted files. Each attempted download checks eligibility on the writer even if cleanup
is delayed. Failed and withdrawn exports retain their request history.
