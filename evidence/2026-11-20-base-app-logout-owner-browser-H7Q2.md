# Base App logout in the owner’s browser

On 2026-11-20 JST, the owner signed out of Base App in the development environment. The log review
used the Access worktree at `bd6477346` and the Governance worktree at `c5b142c1a`. These hashes
identify the worktrees at review time.

| Stage                     | Observed result                                                                                                                                                                           |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Base confirmation         | `GET /sign/out/new` returned 303 and `GET /sign/out/edit` returned 200.                                                                                                                   |
| Base sign-out             | `POST /sign/out` returned 303 toward Visa. The Base handler revokes the local RP session and clears its browser credentials before issuing this redirect.                                 |
| Visa confirmation         | `GET /oidc/logout` reached the confirmation page with 200. `POST /oidc/logout/confirmation` returned 303 after the device logout.                                                         |
| Back-channel notification | Governance received `POST /oidc/closures` and returned 200.                                                                                                                               |
| Base completion           | `GET /sign/out/completion` returned 303 followed by 200. Base requires the matching RP session to be revoked before rendering completion. The subsequent Base App home page returned 200. |

Verification used the Access and Governance development HTTP logs and the logout handlers. This run
establishes completion for the current Base App browser session.
