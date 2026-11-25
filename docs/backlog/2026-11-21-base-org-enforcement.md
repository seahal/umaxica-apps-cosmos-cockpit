# Org Enforcement case page and command self-calls

Open investigation. Based on the 2026-11-21 source review of Governance at
`29587eb1dd21ac3e400a1cefdc1da4b4b0abfff7` with local changes. Deployment reachability
and runtime behavior require confirmation unless an observation is stated below.

## Who

Base Org operators processing App or Org enforcement cases.

## What

Case list, detail and forms, plus case creation, approval, release and appeal review, relay through the Org Support API.

## Where

- [enforcement_cases_controller.rb](../../app/controllers/base/org/support/enforcement_cases_controller.rb)
- [enforcement_cases_controller.rb](../../app/controllers/base/org/api/v0/support/enforcement_cases_controller.rb)
- [base.rb](../../config/routes/base.rb)

## When

When opening a case or requesting a case transition.

## Why

The API mirrors presentation and commands. Local execution must preserve actor eligibility, the realm boundary, transition rules and required evidence.

## How to investigate

Map each action to its policy, transition owner, proof and audit write. Check stale state, repeated actions, and any independent external effect before proposing a local call.

[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md)
