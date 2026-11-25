# Base App social unlink and settings link foundation

Verified at HEAD `ee7adee90d120666a83dc8d20065fa5b27773aa0` with uncommitted work copied
to a temporary workspace and applied to a disposable PostgreSQL 18.7 cluster.

- The protected unlink submission now commits the provider release and audit, or redirects to
  Step-Up when evidence is absent. Tests use the real installed RP evidence and a CSRF token
  obtained from the confirmation page. They cover exact freshness, disallowed methods,
  different owners, verified fallback credentials, replay, lost acknowledgement, both observed
  database lock orders with sign-out, and simultaneous unlinks.
- The latest combined unlink, authentication proof, audit uniqueness, and credential inventory
  run passed 47 tests and 459 assertions. The final settings attempt model and issuer run
  passed 2 tests and 21 assertions. Both runs had zero failures, errors, and skips.
- The Base App RP attempt migration and app Zenith receipt index migrated, rolled back, and
  reapplied. The generated before/after deltas were applied to the existing dumps. A raw RP
  dump comparison reported PostgreSQL `pg_attver` changes on the recreated tables. The dumps
  matched after excluding those metadata lines. The full `db:verify_no_schema_drift` check
  reported the same 16 paths as the preceding social identity verification.
- Previous iterations were corrected after observing cached lock diagnostics, missing signed
  credential test data, and an HTTP fixture that had not enabled CSRF token generation.
- The attempt issuer and state machine are exercised locally. The Access exchanges, completion
  writer, browser handoff, linked-provider sign-in and link-button exposure remain open.
