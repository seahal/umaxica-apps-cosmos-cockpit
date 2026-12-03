# Base authorization entry after the Discovery change

On 2026-11-21 JST the local Governance checkout was at `afef51da7f4fd2ec84ce6ef8d2b9a395c6dc400d`
and Access at `cc7900ab991840401e1aa6bd45dfebb1e15dc943`. Both contained unrelated local changes.
The running server revisions were not independently fingerprinted.

- Read both development Visa OIDC Discovery documents with curl. Each returned an authorization
  endpoint with the issuer's HTTPS origin and the path `/oauth/authorize`.
- Used Playwright with the installed Chromium headless executable and a fresh browser context per
  realm. Opened Base `/sign?ri=jp` and submitted the existing form. For each realm, Base returned
  200 on GET and 303 on POST, Visa returned 303 at `/oauth/authorize`, and Auth returned 200 at
  `/sign/in` after the continuation redirects.
- The browser check ended at the Auth chooser. It covered neither credential submission nor the
  final callback, session commit, or logout. The browser output was restricted to HTTP methods,
  hosts, known paths, and status codes.

The targeted Governance tests for Discovery, PAR and Base entry previously passed with 20 tests and
318 assertions. The adapter test verified that the browser target uses a non-default authorization
path from Discovery and carries only the client identifier and PAR reference.
