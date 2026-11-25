# Base App direct Visa logout browser verification

Governance `13a4a49cc` sends Base App to the discovery-validated Visa logout endpoint using 303.
Visa keeps its Strict cookie, and the completion returns through Jump. Org's launch still uses Jump.
Governance `c3564a224` emits only the boolean presence of the Base session cookie.

The targeted Rails run passed 13 tests and 160 assertions across Base App and Org. Scoped RuboCop
passed. Live Base redirect logs resolved directly to Visa App's `/oidc/logout`.

In the App browser, Visa displayed confirmation (200), accepted the cancellation POST (303), and
recorded `cancelled`. On the return through Jump, Base's status query succeeded (200) and completion
redirected to the original dashboard. That completion branch only accepts a cookie matching the
original active Base session. The dashboard returned 200 without a new sign-in or a callback. The
first diagnostic field name was redacted by the logger. The replacement field was verified to
serialize as a boolean without a credential value.

A confirmed logout in the same observation window recorded `stopped` at Visa and returned through
Base completion (200). The next observed dashboard success followed a fresh sign-in and callback. No
direct protected dashboard request between this completion and that fresh sign-in was observed, so
that browser check remains pending. The earlier pre-change browser test recorded the protected
dashboard redirect to sign-in after a confirmed stop.

## Confirmed stop followed by a protected dashboard request

In the follow-up App browser run, Base launched logout (303), Visa displayed confirmation (200) and
accepted the confirmation POST (303), and Base received the Visa status response (200) and displayed
logout completion (200). Opening the protected dashboard in the same tab then produced 302 and 303
redirects followed by the sign-in page (200), with no intervening authorization callback. The
boolean Base session credential presence was true on logout launch, completion, and the rejected
dashboard request. The dashboard classified it as invalid. No credential value was recorded in this
evidence.
