# Base App login attempt transitions

The Base App RP database owns admission and attempt state. PostgreSQL admits one active attempt per
client and handle digest. `RpLoginAttempt#transition_locked!` checks the transition table and its
database deadline under the slot and row locks. The opaque authorization state identifies one
attempt. A late response never changes a successor.

| From                  | To         | Condition                                                                                                      |
| --------------------- | ---------- | -------------------------------------------------------------------------------------------------------------- |
| No active attempt     | Pending    | The start operation admits a new attempt before sending PAR.                                                   |
| Pending or exchanging | Cancelled  | The explicit restart names the live attempt on the same slot and admits its successor in the same transaction. |
| Pending or exchanging | Expired    | The database clock is at or beyond the deadline.                                                               |
| Pending or exchanging | Failed     | The caller still owns that live attempt and that phase failed.                                                 |
| Pending               | Exchanging | The callback claims the browser-bound attempt and has enough time for exchange.                                |
| Exchanging            | Completed  | Final callback validation and RP session issuance commit together.                                             |

The start operation covers admission, PAR and restart. Browser callback and session completion are
part of the cutover.
