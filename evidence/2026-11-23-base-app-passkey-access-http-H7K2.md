# Base App passkey Access HTTP smoke

Governance HEAD `ee7adee90d120666a83dc8d20065fa5b27773aa0` and Access HEAD `72009faeee9c67eb0c73d704cbfe77223377d6f9`.
Both worktrees included local changes. The exercised controller, schema and API contract included
uncommitted changes in Access.

Ran `direnv exec . env RAILS_ENV=test bin/rails runner` in Access with a temporary HTTP smoke
script. It used the real Rails routes, encrypted session Cookie, CSRF protection, challenge
store, and WebAuthn verification with a virtual authenticator. The script substituted the
Governance API client, Auth host availability, and the test rate-limit backend in process.
The successful run exited 0 and rolled back its test database transaction.

Observed an admission redirect, a clean registration page, options containing six long existing
credential IDs, and a verified candidate submission redirect to the fixed Governance completion
path. This did not exercise a real cross-service call, the Governance browser commit, a subsequent
passkey sign-in, or a real browser. The normal Access Rails test harness remains blocked during
test database preparation by a duplicate organization invitations table on the Org path.
