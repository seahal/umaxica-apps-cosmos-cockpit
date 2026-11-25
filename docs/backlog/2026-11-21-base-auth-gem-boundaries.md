# Base authentication and authorization gem boundaries

Open investigation. Based on the 2026-11-21 source review of Governance at
`29587eb1dd21ac3e400a1cefdc1da4b4b0abfff7` with local changes. Deployment reachability
and runtime behavior require confirmation unless an observation is stated below.

## Who

Base maintainers and the owners of RP sessions, policy rules and issuer contracts.

## What

`openid_connect`, `jwt` and `action_policy` already exist. Browser authentication, principal resolution, internal API authentication and relay-result authorization still coexist.

## Where

- [Gemfile](../../Gemfile)
- [base_rp_session_authenticator.rb](../../app/services/base_rp_session_authenticator.rb)
- [base_api_authority_token_verifier.rb](../../app/adapters/base_api_authority_token_verifier.rb)
- [avatar_remote_result_policy.rb](../../app/policies/avatar_remote_result_policy.rb)
- [base-api-authority-governance-issued-token.md](../../adr/base-api-authority-governance-issued-token.md)

## When

On protected Base requests, internal API calls and any future library migration.

## Why

Changing gems alone leaves ownership and duplicate checks in place. A local route still needs the same resource policy, session lifecycle and externally issued evidence when required.

## How to investigate

Inventory which checks each gem already owns and which are application contracts. Compare local Action Policy decisions with receiver decisions. Track browser credential separation independently and verify compatibility with the deployed FAPI and revocation contracts.

[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md)
