# Base App browser logout retry

Access revision `4837107a1`. Governance revision `8fdde57d7`.

During the requested browser test, the development request logs showed a new App PAR (201), passkey
verification (303), and the Visa session-limit selection (200). The first `POST /sign/in/resolution`
returned 303. A subsequent POST to the same path returned 400. The 303 alone does not establish that
Base completed a new sign-in.

The operator reported pressing confirm on a Visa page. The observed request window contains no
matching Base `/oidc/callback`, `POST /sign/out`, Visa `/oidc/logout` or logout confirmation, or
Base `/sign/out/completion` for this attempt. The session-limit selection is a sign-in step. The
logs do not establish a logout cancellation, return to the original protected page, or termination
of a Base session after logout confirmation. Both logout acceptance cases remain unverified.
Evidence contains only route paths and status codes.

## Browser message follow-up

The operator reported the message that the current sign-in cannot continue and must be restarted.
The Visa App session-limit controller maps its invalid resolution response to that message and
HTTP 400. This matches the second resolution POST in the observed sequence. The exact rejection
condition and the reason the first redirect did not reach the Base callback remain unverified.
