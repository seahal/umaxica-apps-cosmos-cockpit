# Base sign-in completion transitions

Governance owns this lifecycle independently in the Base App and Org RP databases.
`BaseSignInCompletionWriter` is the writer. It acquires the existing browser slot lock, locks the
original login attempt and the completion, and checks the RP database clock. The
[pending authorization ADR](../../adr/base-sign-in-pending-authorization.md) describes the
reservation and activation decisions owned by Visa.

| Transition                         | Writer              | Durable effects                                                                                                                             |
| ---------------------------------- | ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| Admission into review or selection | `create!`           | Bind the verified reservation, subject, original attempt and pending reference. Save the offered explicit differences in staging.           |
| Review to selection                | `stage_review!`     | Apply only decisions for the offered values, or discard on skip.                                                                            |
| Selection to selection             | `stage_selection!`  | Record the confirmed realm-local context and increment the revision.                                                                        |
| Selection to activating            | `begin_activation!` | Freeze the staged selection. A retry retains the same completion ID.                                                                        |
| Activating to completed            | `commit!`           | Commit the ordinary local session and receipt together before the deadline and remove staging.                                              |
| Nonterminal to cancelled           | `cancel!`           | Require Visa's confirmed cancellation even if activation advanced the Base revision. Close the original attempt and remove staging.         |
| Nonterminal to expired             | `expire!`           | At or after the deadline, close the original attempt, remove staging and retain the expired record for authenticated disposition reporting. |

Terminal states are absorbing. The disposition job reports an existing terminal fact and cannot
issue a session. The Account Experience operation runs after the committed session receipt and has
no authority to rewind either session decision.
