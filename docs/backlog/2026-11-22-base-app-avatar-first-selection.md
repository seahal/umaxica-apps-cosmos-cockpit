# Avatar-first selection in Base App

Status: Proposal. No implementation or naming decision has been accepted.

## Proposal

Start with the Avatar the user wants to use. Build the Avatar choices from the current
server-authorized combinations of Persona, organization, unit, and Avatar.

- If the chosen Avatar has one eligible combination, fill in its Persona, organization, and
  unit automatically. The user confirms the selection once.
- If it has several eligible combinations, show only the combinations for that Avatar. Display
  the fields that distinguish the options so the user can choose among them.
- On confirmation, revalidate the complete combination on the server. If it is no longer
  eligible, show the refreshed choices and leave any existing session selection in place.

## Where selection happens

| Component | When | Responsibility |
| --- | --- | --- |
| [Selector](../../app/controllers/base/app/selectors_controller.rb) (`/selector`) | After authentication, before opening the dashboard, when the RP session has no selection | Confirm the initial selection for the session. |
| [Switcher](../../app/controllers/base/app/switchers_controller.rb) (`/switcher`) | After sign-in, when the user opens it from the dashboard | Show the current Avatar and let the user confirm a different eligible combination through the existing switch action. |

Suggested Japanese labels are 「アバターを選択」 for the Selector and 「アバターを切り替え」
for the Switcher. The proposal covers Base App.

## Why

The [Selector and Switcher boundary](../../plans/backlog/2026-11-06-selector-state-machine-connection.md)
already distinguishes initial selection from in-session changes. The Selector presents complete
combinations, and the current [Switcher page](../../src/pages/base/app/switchers/show.tsx) displays
candidates without a browser control to submit a switch. An Avatar-first presentation makes the
common single-combination case a single choice and keeps the two confirmation points.

An Avatar may be usable by multiple Personas through explicit
[Avatar grants](../checklists/avatar-ownership.md#av-7--nm-grants-remain-generation-bound).
The Avatar identifier alone cannot identify the intended combination in every case.
