# Cockpit local Web recovery

HEAD `ee7adee90d120666a83dc8d20065fa5b27773aa0`. The dirty working tree affected results.
In particular, the route file referenced new exit host values while the existing Puma
process held the old boot configuration. Base App returned HTTP 500.

Restarted the local development Web and Vite with the current direnv configuration using
`SKIP_DB_PREPARE=1 bin/dev -m web=1,vite=1,jobs=0`. The development app Zenith migration
status showed all three withdrawal migrations already applied. No DB migration or reset ran.

- Base App and Base Org rendered their public homepages with HTTP 200.
- Base App liveness and the Vite client returned HTTP 200.
- App and Org exit entrypoints returned HTTP 503 while portal login was unavailable.
- Base App readiness returned HTTP 503. Read-only `SELECT 1` checks passed for the writing
  role of all five App readiness records. Connections to the reading role were refused
  for all five.
- The job worker was left stopped. Authenticated withdrawal and exit flows were outside
  this recovery verification.
