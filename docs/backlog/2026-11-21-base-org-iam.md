# Org IAM grant self-calls

Open investigation. Based on the 2026-11-21 source review of Governance at
`29587eb1dd21ac3e400a1cefdc1da4b4b0abfff7` with local changes. Deployment reachability
and runtime behavior require confirmation unless an observation is stated below.

## Who

Base Org operators with grant administration capabilities.

## What

The Org control plane relays grant reads, creation screens, issuance and revocation to its own IAM API.

## Where

- [grants_controller.rb](../../app/controllers/base/org/iam/grants_controller.rb)
- [revocations_controller.rb](../../app/controllers/base/org/iam/grants/revocations_controller.rb)
- [grants_controller.rb](../../app/controllers/base/org/api/v0/iam/grants_controller.rb)

## When

On grant pages and grant mutations.

## Why

The relay adds failure modes while the operation still requires explicit capabilities and, for protected operations, fresh owner-issued proof.

## How to investigate

Separate reads from commands. Identify the required step-up scope, decision point at commit, audit records and refusal paths. Verify externally owned proof before considering any local command change.

[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md)
