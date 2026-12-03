# Persona public ID naming

Status: implementing

The user approved a coordinated rename of Persona references for Base App and Base Org. The existing
ClientPersona or Agent public ID remains authoritative, including the value in each session
selection and avatar group. The selection tuple retains its positions. Account credentials,
principal identifiers, and realm authorization remain governed by their existing contracts.

- AC-1: Reversible column renames preserve all rows, values, constraints and indexes in
  `rp_base_app_session_selections`, `rp_base_org_session_selections` and `avatar_groups`.
- AC-2: Forms and API responses use `persona_public_id`. Selection requests temporarily accept
  `account_public_id` and refuse inconsistent or malformed values before candidate resolution.
- AC-3: Existing active selections and memberships remain usable. Foreign Persona references
  continue to fail the same authorization checks.

Run the column changes with affected application processes stopped, including workers and domain API
instances. Bring them up with the revised application only after all three changes succeed. If any
database fails to migrate, keep processes stopped and reverse the completed migrations before
restarting the previous release. No backfill or change to the stored identifier is needed.

Remove old-key acceptance once the deployed forms and API consumers use the new field and the agreed
transition window for old form submissions has elapsed. Verify consumers before removal.

The Access checkout also has models for the two RP selection tables. Their runtime session
predicates check existence by session foreign key. The model validations still name the old column.
Before scheduling a shared deployment, confirm that no Access writer invokes those validations
against the migrated database. Coordinate any required Access model release with its owner. The
Access legacy token key is a separate cross-service protocol field.
