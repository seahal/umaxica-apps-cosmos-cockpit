# Base App first-method enrollment

Governance owns this axis on `ClientFirstMethodEnrollment` in App Zenith. It covers signed-in first
email and TOTP enrollment. The Access ceremony proves the selected credential and the Base browser
confirms installation. The receipt and credential share one Zenith transaction.

| Transition          | Writer                                | Required evidence                                                                                                                                                                                    |
| ------------------- | ------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Create issued       | RpFirstMethodEnrollment.issue         | Normal-mode client, live eligible RP session, no prior method and a Base browser binding. A retry for this method and browser reuses the unexpired attempt.                                          |
| Issued to admitted  | ClientFirstMethodEnrollment#admit!    | Signed APP Access admission, matching method and attempt. Only the same Access ceremony can retry.                                                                                                   |
| Admitted to proved  | ClientFirstMethodEnrollment#prove!    | Signed APP Access candidate bound to the same client, method, attempt and ceremony. The encrypted candidate is immutable across retries.                                                             |
| Proved to completed | ClientFirstMethodEnrollment#complete! | Original Base session and browser present the unexpired result. The writer rechecks first-method eligibility under the client lock and writes the credential, audit receipt and completion together. |

Every transition uses the writer database clock. Unfinished attempts expire ten minutes after
issuance. The registration purge job removes expired unfinished records. Completion replaces the
candidate with the credential reference. The completed row is durable credential history.
