# Org Support directory and session revocation self-calls

Open investigation. Based on the 2026-11-21 source review of Governance at
`29587eb1dd21ac3e400a1cefdc1da4b4b0abfff7` with local changes. Deployment reachability
and runtime behavior require confirmation unless an observation is stated below.

## Who

Base Org Support operators acting on App accounts.

## What

Support landing, account search and detail, revocation screens, commands and receipts use the Org API.

## Where

- [support_controller.rb](../../app/controllers/base/org/support_controller.rb)
- [clients_controller.rb](../../app/controllers/base/org/support/clients_controller.rb)
- [revocations_controller.rb](../../app/controllers/base/org/support/clients/revocations_controller.rb)
- [accounts_controller.rb](../../app/controllers/base/org/api/v0/support/accounts_controller.rb)

## When

During support lookup or a protected session revocation.

## Why

The lookup depends on the relay. Revocation also crosses a deliberate Org-to-App authorization boundary and may involve sessions owned outside Governance.

## How to investigate

Trace actor, target realm, response field allowlist and audit receipt. Separate Governance session writes from any Access-owned revocation. Check capability and step-up refusal and repeated commands.

[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md)
