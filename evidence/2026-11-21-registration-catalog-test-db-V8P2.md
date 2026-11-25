# Registration catalog verification

Tested Governance HEAD `c7d2d7e48d83326e50deca581ed14adafa4c8e85`.
The worktree had unrelated edits, including a change to `base_app_email_h1_ingress_test.rb`.

The local `test_app_zenith_db` recorded migration `20261102064911` as applied, but
`client_registration_completion_methods` was empty. The registration suite reported one failure
and four errors. A schema dump carries migration versions without the lookup rows. The repository
already addresses this in two places. The test preparation task migrates empty databases with
`skip_initialize: true`, and development seeds restore the catalogs after a structure load.

The local repair restored the four migration-defined method rows in the test writer database and
checked the twelve writer clones under the test process lock, filling only empty catalogs. The
cloner uses a schema stamp, so a row-only repair to the source does not invalidate existing clones.

```sh
direnv exec . bin/rails test test/integration/base_app_email_h1_ingress_test.rb \
  test/integration/base_app_registration_cancellation_ingress_test.rb \
  test/operations/client_registration_account_creator_test.rb \
  test/models/registration_completion_uniqueness_test.rb --seed 3858
```

Result with the default twelve workers: 9 runs, 46 assertions, zero failures, errors or skips.
A fresh database bootstrap and live browser registration remain unverified by this run.
