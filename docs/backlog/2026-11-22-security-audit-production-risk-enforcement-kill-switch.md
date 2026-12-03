# `RISK_ENFORCEMENT_DISABLED=true` kill-switch permitted in production

Status: open (Medium finding from 2026-11-22 security audit).
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.

## Affected locations

- `config/initializers/risk_enforcement.rb:13-23`
- `app/services/sign_risk_enforcer.rb:44-49`
- `app/services/sign_risk_emitter.rb:85-90`

## Observation

Setting `ENV["RISK_ENFORCEMENT_DISABLED"] == "true"` forces both `SignRiskEnforcer.feature_enabled?`
and `SignRiskEmitter.feature_enabled?` to return `false` even in `Rails.env.production?`, emitting
only a boot-time `Rails.logger.warn`.

## Risk

A stray or unauthorized environment variable in production simultaneously disables automated
refresh-token reuse revocation, step-up risk enforcement, and durable risk-occurrence audit
persistence.

## Recommended remediation

Raise at boot if `RISK_ENFORCEMENT_DISABLED=true` in production (fail closed), or decouple durable
audit persistence (`SignRiskEmitter`) from automated revocation (`SignRiskEnforcer`) behind an
explicit, audited break-glass control.
