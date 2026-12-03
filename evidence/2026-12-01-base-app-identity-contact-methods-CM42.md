# Base App identity contact methods

HEAD: `966f5044adcab0a4f0080789752f9a8315074938`

Verified the working tree with the uncommitted Base App identity section, locale, shared dashboard
render order, and test edits. The checkout already contained unrelated changes, including changes to
Base App identity and its Inertia contract.

- `bun x vitest run gait/features/dashboards/base_dashboard_identity.test.tsx` passed all eight
  tests. The new case checks the Profile and Contact methods sections, link order, and provider
  status copy.
- Focused RuboCop passed for the identity controller and Inertia contract test. Both locale bundles
  parsed and resolved their expected heading.
- `bin/rails test test/integration/inertia_page_contract_test.rb` could not boot because
  `PUBLIC_BASE_SERVICE_URL` was missing, including with `RAILS_ENV=test`.
- `bun run check` stopped on lint and type errors outside the changed files, including missing
  Withdrawal page imports.
- The authenticated production page was not verified. No deployment was performed.

The follow-up adds a localized Social connections subheading above the provider entries in the same
Contact methods section. The focused dashboard test (eight tests), formatting, controller RuboCop,
and locale lookups passed with these additional working-tree changes.

The heading-size follow-up matches Social connections to Contact methods and Profile in size,
weight, and color while preserving its semantic subheading level. The dashboard tests (eight tests),
focused formatting check, and `git diff --check` passed.
