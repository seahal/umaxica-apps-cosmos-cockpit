# Secret rename through the Base App RP

Base HEAD `987bf8f96c19e28f57c9b928bad0dc4e503b77a0`. The checkout already contained unrelated
changes, including shared fixtures and other identity work.

Replaced the JWT-only HTTP assertion with coverage in the existing RP browser journey. A fresh RP
session without Step-Up receives the rename challenge. The view-scope verification path does not
authorize rename. Both rejection paths preserve the name and audit outbox. The callback for the
admitted rename intent uses `BaseAppSecretManagement::SCOPE`. Empty name returns 422 without a
write. A valid name commits the rename and one rename audit event.

The RP callback class seeds its own actors and sessions. Selecting no fixtures avoids the unrelated
`client_accounts` foreign-key failure that occurred before the focused test body ran.

`PARALLEL_WORKERS=1 bin/rails test test/operations/rp_step_up_callback_test.rb --include '/Secret screen/'`
passed with 1 run and 89 assertions. Access HTTP replies are stubbed at the outbound boundary.
Focused RuboCop and the diff whitespace check passed.
