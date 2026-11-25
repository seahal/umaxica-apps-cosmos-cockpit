# Client external identity transition inventory

Governance owns the Base App Client's binding record in App Zenith. The provider and Access own
their authentication ceremonies. The binding has a recorded provider state and an independent
release fact. Base App shows an unreleased `active` record as linked, an unreleased provider-revoked
record as revoked, and the absence of an unreleased record as not linked.

| From | To | Writer and conditions |
| --- | --- | --- |
| No binding | `active`, unreleased | `ClientRegistrationAccountCreator` creates the binding from the verified signup proof. |
| Unreleased `active`, `consent_revoked` or `account_deleted` | `consent_revoked`, released | `WithdrawalPersonalDataAnonymizer` calls `ClientExternalIdentity#release!` under the subject lock, records the audit event and deletes the binding in its withdrawal transaction. |
| Released binding | Deleted | Withdrawal anonymization preserves its existing audit history and deletes the binding. |
| Unreleased `active`, `consent_revoked` or `account_deleted` | `unlinked`, released | `BaseAppSocialUnlinkOperation` calls `ClientExternalIdentity#unlink_for_settings!` and records the `unlinked` event in the same principal transaction. The settings endpoint requires live Step-Up and preserves a confirmed alternative before releasing an active provider. |

`consent_revoked` and `account_deleted` can exist as unreleased provider states. Provider
notifications are outside the scope of the Base App unlink work. The release trigger prevents
reactivation or rewriting of the recorded release timestamp. A later link requires a new binding
row. The schema accepts `unlinked` for user-initiated release.

[Accepted Base App social identity spec](../../specs/base-app-social-identity-management/spec.md)
