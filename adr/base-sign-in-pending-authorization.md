# Pending sign-in authorization for Base App and Org

Status: Accepted on 2026-11-30, including ordinary credential and browser Cookie delivery contracts.

## Context

The [November 30 owner decisions](../docs/backlog/2026-11-22-base-app-sign-in-completion.md) place
Experience review and initial selection before ordinary Base RP issuance for App and Org. Today Visa
grants a root session before the Base callback redeems its normal authorization code. The existing
code and token contract therefore cannot represent the new pending stage.

## Authority boundary

Visa owns admission capacity, the reserved slot, and the single winning activation decision. Count
eligible active root sessions and pending reservations while holding the realm-local subject lock,
with capacity of two for App and one for Org. Base owns only its pending browser credential and the
exact selector and review submission. The existing Base session installer runs after Base verifies
the activation receipt and all local preconditions.

A pending proof is scoped to the registered Base client, original browser, exact authorization
result, and immutable deadline. Visa's standard OAuth exchange and normal SSO checks continue to
require established authority. The pending proof can reach only the new completion resources. The
App and Org proofs, tables, signing authority, and Cookies are distinct. Other relying parties
retain their existing contract.

The issuing service checks revocation, cancellation, admission capacity, and deadline under its
existing security ownership. Each owner uses the database clock and an explicit transition writer.
Keep the existing cooldown and admission requirements. Record expiry, cancellation, and activation
decisions without capturing preference values or credentials. Base's response can carry its own
session Cookie after commit. A separate one-time Visa browser continuation verifies Base's committed
receipt before delivering the Visa Cookie.

## Recovery

Use a durable, client-authenticated activation receipt and a separate Base completion receipt to
reconcile a lost response. A committed Base receipt preserves both sessions. If the deadline passes
without Base issuance, Base's writer records an expired tombstone under the same local lock as
issuance. Visa can revoke the newly activated root after authenticating that tombstone. An
unavailable Base leaves the result uncertain. Reconciliation preserves the immutable Base issuance
deadline. Cookie delivery uses a separate browser-bound POST on Visa.

Account Experience is applied after both session decisions commit. A failure to apply staging
preserves the completed sign-in and clears staged values. Already terminated sessions remain
terminated.

## Review

The [Phase 2 specification](../specs/base-sign-in-completion/spec.md) contains the schema and
protocol contracts, registration evidence limits, and acceptance conditions. It also records the
additional shapes required for renewable Base sessions and one-time Visa Cookie delivery. Keep
coordinated rollout disabled until the final handoff passes acceptance.
