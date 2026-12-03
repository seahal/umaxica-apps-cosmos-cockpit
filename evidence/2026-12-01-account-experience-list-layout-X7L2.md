# Account Experience list layout

HEAD: `987bf8f96c19e28f57c9b928bad0dc4e503b77a0`

The working tree contains the uncommitted Experience settings feature and the single-panel layout
change. Group headings, link destinations, and separate account reset confirmation are preserved.

- Focused Experience and dashboard Vitest suites passed all 16 tests. Focused Oxlint, formatting,
  and `git diff --check` passed.
- A Playwright Chromium check of the public `/guest?ri=jp` returned HTTP 200 and saw the visible
  Japanese guest dashboard heading.
- The authenticated public Account Experience page was not exercised with an account.
