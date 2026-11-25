# Base post-sign-in dependency checks

Governance HEAD was `e75334f879db41cb4b1365b4249d33f16afc14f2` during the account and organization
checks. Both repositories contained unrelated local work.

- In the preference API regression, authenticated requests to the App and Org hosts reproduced HTTP
  503 before `750fe0392`. With the fix and the additional boundary cases in `903d7c9b4`, the
  preference browser API suite passed (19 tests, 1,027 assertions). Both realms returned 401 for a
  revoked session or a session from the other realm. Anonymous requests still worked.
- The development Avatar groups transport attempted the public Base hostname on the local Rails port
  and timed out. The same unauthenticated GET sent to the loopback listener with the canonical Host
  header returned 401. `e75334f87` uses that listener for the existing development-only local
  transport and logs sanitized failure metadata. The Avatar adapter and switcher authority suites
  passed (11 tests, 126 assertions).
- The inspected account and organization controllers use Governance in-process candidate queries in
  the current working tree. Their four controller tests and the standing route contract test passed
  together (22 tests, 70 assertions). The controller tests include signed-in reads with outbound
  HTTP forbidden. Those files had unrelated uncommitted edits, and the route contract does not test
  an authenticated standing-page response.

Signed-in browser verification of the preference, groups, accounts, organizations and standing pages
remains open.
