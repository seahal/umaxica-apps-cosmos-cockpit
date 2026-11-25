# Base App logout return lost the launch session cookie

Governance HEAD was `213b476184b14e4a40cfe2ed76ef8209d7f6fa76` and Access HEAD was
`51db17c29c837b727f90d82b8bd9c63022b76b6b`. Both development worktrees had unrelated edits.

A fresh Chromium profile used a disposable App passkey and reached the authenticated dashboard with
`200`. It submitted the ordinary dashboard logout form. Base's `303` issued a Rails session cookie
containing the logout notice reference. Afterwards, same-origin preferences and dashboard image
responses wrote that cookie name. The test retained response and request cookie values only in
browser memory and recorded equality as a boolean.

The Visa confirmation page returned `200`; its cancel POST returned `303`. The first Base Jump
return already carried a cookie different from the launch value. The canonical Base completion
returned `404` without querying Visa's session status. The earlier fix prevents successful Jump
return responses from rewriting that cookie, but it does not preserve the launch notice when a
different response overwrites the Rails session cookie before return.

A logout notice transport independent of ordinary Rails session writes requires a design decision.
The current browser behavior, data, and cookie policy were unchanged by this check.
