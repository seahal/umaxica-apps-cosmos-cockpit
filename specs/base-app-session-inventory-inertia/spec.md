# Base App session inventory in Inertia

Status: verified

The user authorized migrating the existing Base App session inventory and its reference delivery.
Keep the existing routes, account scope, active-session ordering and labels, current-session
exclusion, CSRF, Step-Up and one/all-other-session revocation. Do not change current-browser logout.

- AC-1: Initial HTML and Inertia visits return the inventory screen without signed references,
  session identifiers or session rows in the page object.
- AC-2: The same authorized GET offers a separate, non-cacheable browser JSON representation. It
  returns only display fields and action URLs for eligible sessions. Inertia requests cannot
  retrieve this representation.
- AC-3: The browser keeps inventory data in component state and uses ordinary CSRF-protected
  document forms for revocation. Step-Up navigates and requires a new submission as before.
- AC-4: Existing current-browser sign-out and history cleanup are unchanged.

Verify the two representations, signed-out denial, isolation, and revocation by integration tests.
Verify browser fetch options, failure feedback, and the document forms by frontend tests. Review
current-browser sign-out against its existing Rails tests and documentation.

The Rails request and frontend component checks cover AC-1 through AC-4 within their stated scope.
See [verification evidence](../../evidence/2026-11-30-base-session-inventory-inertia-N7Q2.md).
