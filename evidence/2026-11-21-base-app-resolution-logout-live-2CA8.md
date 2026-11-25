# App browser sign-in resolution and Visa logout

Access revision `59061913a`. Governance revision `090bd1f8f`.

In a new browser window, Visa accepted the session selection POST (303). Base received
`GET /oidc/callback` (303), Visa's token exchange completed (200), and the protected Base
`/dashboard` returned 200.

Base then launched logout with `POST /sign/out` (303). Visa displayed its confirmation (200) and
accepted `POST /oidc/logout/confirmation` (303). The Access log recorded `stopped`. Base queried the
logout result (200) and rendered `/sign/out/completion` (200). A subsequent visit to the protected
dashboard led to `/sign` (200). Signing in again returned the dashboard to 200.

The observed requests after the next sign-in did not include a second logout launch or a Visa
cancellation. Returning to the original page after cancellation remains to be verified in a live App
browser.

## Browser cancellation attempt

Base App accepted the dashboard's logout POST (303). After Visa's 303 and 302 navigation responses,
the Visa logout entry returned 403. Access recorded `missing_access_token` for the App logout
refusal. The operator reported the forbidden message. The confirmation page did not open, and no
confirmation POST or Base logout completion appeared in this attempt.

Reopening the protected dashboard in the same tab led to `/sign` (200). A subsequent sign-in
returned `/dashboard` to 200. The pre-existing session did not grant dashboard access during the
direct check. The logs do not establish why it was unavailable or that Visa revoked it. Cancellation
and same-session return could not be exercised beyond the 403 entry refusal.
