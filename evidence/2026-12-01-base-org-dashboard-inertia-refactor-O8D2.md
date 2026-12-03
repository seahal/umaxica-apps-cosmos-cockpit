# Base Org dashboard Inertia refactor

HEAD: `987bf8f96c19e28f57c9b928bad0dc4e503b77a0`

Verified the working-tree Org payload, shared App/Org dashboard renderer, and dashboard tests. Org
still owns its description and capability-filtered administration destinations. Other Org pages
retain the generic section renderer. No route, authentication, or capability checks changed.

- Focused Vitest passed ten tests, including Org description, absent Avatar, and link order.
- Focused Oxlint, formatting, RuboCop, and `git diff --check` passed.
- The Org staff console and runtime ownership Rails tests could not boot because
  `PUBLIC_BASE_SERVICE_URL` was not set. No authenticated browser verification or deployment ran.
- Separately, a standalone Ruby check confirmed that the existing working-tree RuntimeRole change
  resolves `base/app/guests` to `rp-base-app-ww`. The committed HEAD does not register the
  controller. This refactor did not edit that file.
