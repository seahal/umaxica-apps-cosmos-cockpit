# Base App dashboard Persona link

HEAD: `987bf8f96c19e28f57c9b928bad0dc4e503b77a0`

The uncommitted Base App dashboard change relabels the existing Persona directory link and preserves
its route and region. It adds English and Japanese labels and extends the existing
selector-to-dashboard request test. Other worktree changes are outside this check.

- `git diff --check`, scoped Ruby syntax and RuboCop checks, and YAML label checks passed.
- `bin/rails test test/controllers/base/app/rp_selector_flow_test.rb` did not boot because the
  required `PUBLIC_BASE_SERVICE_URL` was missing. No deployed browser check ran.
