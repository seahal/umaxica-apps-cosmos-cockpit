# Persona internal vocabulary

HEAD: `987bf8f96c19e28f57c9b928bad0dc4e503b77a0`

The uncommitted rename covers the Persona finder, selectable candidate objects, surface
configuration, and Persona authorization policy. The existing RP login account configuration,
serialized selection keys and database columns remain unchanged.

Scoped Ruby syntax and RuboCop checks and `git diff --check` were run. The focused `bin/rails test`
for the switcher, Persona policy and Persona browser controller stopped during boot because
`PUBLIC_BASE_SERVICE_URL` was missing. No request assertions ran.
