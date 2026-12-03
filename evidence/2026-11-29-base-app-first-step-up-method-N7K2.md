# First Step-Up method verification

Tested local uncommitted changes on Base 0ba421dae9c60a5dceb0a88b067ee726deac654d and Access
998c197770e28b214a4405704d991c24cad51477. Both trees also contained unrelated changes. The Rails
checks used disposable test data.

- AC-1 and AC-5. The Base verification, first-method admission and passkey tests covered the
  Normal-mode chooser, existing history, session restrictions and passkey enrollment authorization.
  The final focused Base Rails run passed 43 tests / 422 assertions. The StepUpAdmission Vitest
  suite passed all four UI tests, including the three registration links.
- AC-2 and AC-4. A temporary two-process Rack integration driver submitted real forms with CSRF
  tokens and independent Base and Access cookies. It exercised both email and TOTP through
  completion, queried subsequent Step-Up choices through the signed API, and checked rejection of
  the consumed TOTP code. Base passed 23 assertions and Access passed 19. Mail used the test
  delivery adapter. The Access passkey registration controller passed 7 tests / 39 assertions,
  including user verification and the return to Base. No hardware authenticator was exercised.
- AC-3 and AC-4. The Base operation suite included competing first credentials, replay,
  browser/session binding, administrative invalidation, and mode changes. Four tests / 36 assertions
  passed. The Access email/TOTP, route inventory, model and retention selection passed 12 tests /
  110 assertions.

Broader checks surfaced outstanding issues outside the new routes. The Base 66-test run had two
failures in Secret sign-in throttling and existing public route classifications. Access's full
public entrypoint and sign-entry guard selection retained five failures; the ten new registration
routes pass their scoped inventory. Base frontend type checking reported missing withdrawal imports.
Full schema-drift verification is outstanding because of local schema differences in Access and a
Base test-database HMAC definer role mismatch. Both working trees passed git diff --check.
Production deployment, external mail delivery and device testing were outside this verification.
