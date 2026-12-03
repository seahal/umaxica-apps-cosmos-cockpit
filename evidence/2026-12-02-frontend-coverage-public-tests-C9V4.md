# Frontend coverage through public behavior

Date: 2026-12-02
HEAD: `8a04fe1b98fa7588376ee1ed85d1810938fec2fa` (uncommitted worktree, other sessions editing)

## Added tests (exported components and functions only)

- `gait/entrypoints/inertia.test.ts`: the CSRF request hook `surface.ts` registers, and non-Base
  theme following.
- `gait/features/experience/experience_settings.test.tsx`: description, back link, saving states,
  field errors, the reset kind and unconfirmed reset.
- `gait/features/sign_in_completion/pending_sign_in.test.tsx`: a second submit is ignored in flight.
- `gait/entrypoints/session_tabs.test.ts`: a same-tab session change clears history without reload.
- `gait/features/base_identity/passkey_screens.test.tsx`, `credential_detail.test.tsx`: new.
- `gait/components/chrome/cookie_banner.test.tsx`, `gait/features/base/step_up_admission.test.tsx`.

## Results

- `bun run test:coverage`: lines 96.81% -> 99.38%, branches 93.56% -> 96.93%. All tests in the new
  and edited files pass; oxlint, oxfmt and typecheck are clean for them.
- Re-export-only `src/pages/**` modules report 0% under v8 even when tests import them; not
  reachable by more tests.

## Rails (measured, not yet changed)

`COVERAGE=true bin/rails test`: lines 88.99%, branches 58.29%. About 700 uncovered lines are
unreachable: `PreferenceSignScreenActions` and `ComPreferenceScreenWrites` have no includer, and
`PreferenceCore`, `ComSelectablePreferenceScreen` and `PreferenceWebThemeEndpoint` are reached only
through them. Next reachable targets: `Base::Org::Api::V0::Iam::GrantsController` (no authenticated
call reaches `index`), Avatar ownership transfer operations, `OidcCallback`, `CommonRedirect`.
