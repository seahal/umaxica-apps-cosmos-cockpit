# Group and Avatar membership self-calls

Open investigation. Based on the 2026-11-21 source review of Governance at
`29587eb1dd21ac3e400a1cefdc1da4b4b0abfff7` with local changes. Deployment reachability
and runtime behavior require confirmation unless an observation is stated below.

## Who

Base App clients managing their groups.

## What

The organization detail links to in-request group list and detail pages scoped to the selected
account and the organization that currently owns each group. The detail lists active memberships
for Avatars owned by that organization and visible to the viewer. The standalone group list, group
writes, and Avatar attachment, reordering and removal still relay to the Base App Avatar API.

## Where

- [groups_controller.rb](../../app/controllers/base/app/groups_controller.rb)
- [group_avatar_memberships_controller.rb](../../app/controllers/base/app/group_avatar_memberships_controller.rb)
- [base.rb](../../config/routes/base.rb)

## When

On group page loads and group mutations.

## Why

The page depends on a second request to local domain logic. Writes also depend on correct policy, ownership and transaction boundaries.

## How to investigate

Trace API operations and audit requirements. Compare local reads separately from writes. Check cross-persona refusal, ownership changes during a write, and repeat submissions.

[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md)
