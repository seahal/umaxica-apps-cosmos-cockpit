# Base Identity features removed in the Cosmos split

Open decision. Based on a 2026-11-21 history review of Governance (`git log`, `git diff
f56c805bc HEAD -- config/routes/base.rb`). The production page was not inspected; findings come
from repository history only. Whether each feature should return is undecided and is to be
discussed with the owner.

## Who

Signed-in Base App and Base Org clients using `/identity` (for example
`https://www.umaxica.app/identity?ri=jp`).

## What

Commit `eedf4f51e` ("Checkpoint Cosmos split work in progress (2026-11-13)", unverified
checkpoint: hooks, tests and static checks not run) removed most Base Identity routes and
controllers that existed at `f56c805bc` (2026-11-06). It also deleted `config/routes/auth.rb`,
including the Auth settings pages for Google and Apple links (`settings/googles`,
`settings/apples`).

Identity hub links (`app/controllers/base/app/identities_controller.rb`) over time:

| Commit (date) | Hub links |
| --- | --- |
| `4a3577c94` (2026-09-13) | emails, telephones, birthdate, secrets, activities, standing, withdrawal |
| `305ed13f2` (2026-09-18) | adds sessions |
| `24739269f` to `f56c805bc` (2026-10-07 to 2026-11-06) | secrets removed; passkey, totp added |
| `eedf4f51e` and later | sessions removed |

At `f56c805bc`, both hubs linked to the linked social identities index.

Routes removed from Base App (and partly Base Org) by `eedf4f51e`:

| Feature | Removed routes | Nature |
| --- | --- | --- |
| Linked social identities | `identity/social_identities#index` | Restored in Governance for the signed-in App client and Org operator. The App hub displays Google and Apple status directly. The Org hub links to a separate provider status page. |
| Signed-in sessions | `sessions` (index, show, destroy), `sessions/other` | App lists active Base App RP sessions and supports signing out one or all other local sessions after step-up. OP sessions, OP revocation, and the Org inventory remain open. |
| Email management | `identity/emails` edit/update/destroy, `identity/emails/registration` (+ redelivery) | Delivery preferences restored in App and Org with existing Base step-up. Address changes and removal remain open. |
| Telephone management | `identity/telephones` new/create/edit/destroy, `identity/telephones/registration` | App and Org list records. The former edit page only offered removal, which remains open with the credential revocation contract. |
| Passkey and TOTP management | `identity/passkeys`, `identity/totps` new/create/update/destroy (index and show remain) | Name changes restored for App and Org passkeys and App TOTP with existing Base step-up. Registration and removal remain open. |
| Recovery | `identity/recovery`, `recovery/session`, `recovery/appeals`, `recovery/completion` | ceremony |
| MFA | `identity/mfa/reset`, `identity/mfa/challenge` | App restores the reset availability message and a challenge page linking to the existing Access-backed verification flow. Mode changes and reset execution remain open. |
| Sensitive admission | `identity/sensitive_admission_confirmation` | ceremony |
| Social sign-in | `social` Google and Apple callbacks, `social/authentication/continuation` | ceremony |
| Sign-out and OIDC | `/sign/out`, `out/completion`, `oidc/callback`, `oidc/closures` | RP flow |
| Ceremony bindings | `ceremony_bindings/:binding_ref/confirmation` | ceremony |
| Avatars | `avatars` (+ follow, block, mute), `avatar_ownership_transfers` | Base App restores the read-only list and detail. Creation, editing, social actions, and transfers remain open. |

## Why

`plans/2026-11-13-remove-unreachable-ceremony-code-work-order.md` records the owner decision
that Access runs every authentication ceremony and Governance keeps identity data and credential
records. Removing ceremonies matches that decision. Data views and data management (linked
social identities, sessions, email and telephone records, avatars) are not ceremonies, and
`2026-11-12-access-governance-data-ownership.md` expects Governance screens for credentials and
signed-in sessions. History does not show whether their removal was intended or collateral.

## How to decide

For each row, decide: restore in Governance, delegate to an Access ceremony reached from
Governance, or retire. Previous implementations can be read with
`git show f56c805bc:<path>` (for example
`app/controllers/base/app/identity/social_identities_controller.rb`,
`app/controllers/base/app/identity/sessions_controller.rb`). Restored data screens must follow the
data ownership exchanges (lookup, OP data query, revocation command) rather than the removed
in-process implementations.

Related: [Access and Governance data ownership](2026-11-12-access-governance-data-ownership.md),
[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md).
