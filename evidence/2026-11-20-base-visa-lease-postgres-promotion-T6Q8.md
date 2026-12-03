# Base session deadline after a PostgreSQL promotion

Governance was at `81cf203c44cc2d0642e59ad14c9bdf17e3a72aa5`. The working tree contained unrelated
changes. The run used PostgreSQL 18.6 and the App and Org RP structures. The restore filtered
`pg_attver` dump annotations unsupported by the drill image. It used disposable Base sessions in an
isolated Podman pod. The shared development databases were untouched.

The Ruby runner created a session in each realm using `RpCallbackCommitter`, installed a 300-second
confirmation through `BaseRpSessionAuthenticator`, then made the Visa status adapter raise an
unavailable result. There was no back-channel notification. Time zero was the simulated Visa outage
immediately after both confirmations. The runner used a monotonic clock for elapsed time and sent
requests through Rails using `Rack::MockRequest`.

PostgreSQL streamed the initial state to a real standby using
`pg_basebackup -R -X stream --checkpoint=fast`. Both realms refused the cached session on the
standby. The primary was stopped and the standby promoted with `SELECT pg_promote(true, 15)`. The
promoted instance accepted writes 0.36 seconds after the simulated outage. A separate Ruby process
confirmed that, before expiry, the promoted instance could still authorize both fixture sessions
from the existing confirmations.

| Realm | Protected dashboard after 300 s | Protected dashboard after 330 s | Protected API write with a fresh bearer               |
| ----- | ------------------------------- | ------------------------------- | ----------------------------------------------------- |
| App   | 503 at 300.02 s                 | 503 at 330.01 s                 | 503 at confirmation expiry and again 30 seconds later |
| Org   | 503 at 300.03 s                 | 503 at 330.02 s                 | 503 at confirmation expiry and again 30 seconds later |

The fresh-bearer runner verified that each API request reached the Visa status check and returned
`Cache-Control: no-store`. Requests with the originally issued, expired bearer returned 401 and were
excluded from the API-write result in the table.

This run verifies the Base authorization controls after a physical PostgreSQL promotion with no
notification and simulated Visa unavailability. It did not commit a real Visa logout, exercise the
deployed ingress or reproduce a promotion that loses committed revocation records. Those remain
separate from the observed timing results.
