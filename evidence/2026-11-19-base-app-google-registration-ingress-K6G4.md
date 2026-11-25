# Base App Google registration ingress

Baseline: Governance `3a05a1e1d`, Access `a2693f5bb`.

The approved Google-only registration uses the pre-split confirmation and birthdate sequence
and produces an AAL1 authentication event. The Governance registration receiver accepts an
encrypted, signed H1 at the historical confirmation resource. The authenticated fields include
method `google`, the provider issuer and audience, the opaque Google subject, the proof time and
birthdate. The issuer must be canonical. Auth is responsible for pinning and verifying the
provider audience before signing H1.

Governance serializes claims for the same provider issuer and subject and uses the existing
unique index as a backstop. One transaction creates the Client, Google link, audit event and
completed registration. It creates no email binding or passkey. The signed completion sent
through Jump goes to the existing Google answer URL and carries the initial authentication epoch.

The integration and registration tests ran with local proof keys. Result: 7 tests, 95 assertions,
including duplicate-subject refusal, existing email H1/H3 and cancellation concurrency.
Google provider authentication and the Auth browser screens and answer handler are pending.
