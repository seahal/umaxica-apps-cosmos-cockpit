# Unused environment variable removal from .envrc files

Date: 2026-12-02 HEAD: `8a04fe1b98fa7588376ee1ed85d1810938fec2fa` Scope: `.envrc` (tracked) and
`.envrc.local` (ignored). Extensive pre-existing uncommitted changes in the worktree were preserved.
Values were not printed or recorded; only names were inspected. Follows
`evidence/2026-11-10-unused-environment-variables-U7E2.md`, which cleaned the `.env*` files but not
`.envrc`.

## Removed: 12 names

From `.envrc` (6 lines):

- `PRIVATE_GUID_SERVICE_URL`
- `PRIVATE_VISA_SERVICE_URL`, `PRIVATE_VISA_CORPORATE_URL`, `PRIVATE_VISA_STAFF_URL`
- `PUBLIC_VISA_CORPORATE_URL`
- `DEVCONTAINER`

From `.envrc.local` (6 lines):

- `DISPLAY_SNAPSHOT_{APP,COM,ORG}_{PRIVATE,PUBLIC}_KEY`

## Kept after verification: 2 names

`PUBLIC_VISA_SERVICE_URL` and `PUBLIC_VISA_STAFF_URL` have no literal reader. However,
`ConfigValues::HostFamilyValues.visa_key` (`lib/config_values_host_family_values.rb:67`) constructs
`VISA_#{surface}_URL` / `PUBLIC_VISA_#{surface}_URL` for `SERVICE` and `STAFF`. An initial removal
made boot fail with
`KeyError: Missing required ENV key: VISA_SERVICE_URL or PUBLIC_VISA_SERVICE_URL`, so both names
were restored. `CORPORATE` is never requested.

## Search method

- Exact-name `git grep -w` over tracked files, excluding env definition files and prose (`docs/`,
  `adr/`, `plans/`, `research/`, `specs/`, `evidence/`, `*.md`).
- Constructed-name search for interpolated `*_URL` / `*_KEY` names and ENV iteration in `app/`,
  `lib/`, `config/`, `bin/` and `test/`. Remaining iteration sites do not read removed names:
  `ConfigValues::JumpGatewayValues::REMOVED_ENV` lists Jump names only;
  `JitSecurityJwtLocalKeysetInstaller#drop_private_keys_outside_rp_cell!` only deletes
  `*_PRIVATE_KEY` entries.

## Checks

- `bash -n` on both files: passed.
- `direnv exec . bin/rails runner 'puts "BOOTED"'`: printed `BOOTED`.
- `bin/rails test test/lib/config_values/ test/lib/runtime_role*`: 72 runs, 1 failure, 1 error.
  Identical result with the original files restored, so both are pre-existing:
  `RuntimeRoleRouteOwnershipTest` reports unowned `exit/*` routes from in-progress work.

## Remaining gaps

- `.github/workflows/ci.yml` still defines unused names noted in the 2026-11-10 record (for example
  `PUBLIC_GUID_SERVICE_URL`). Not changed here.
- `adr/guid-identifier-surface.md` lists `PRIVATE_GUID_SERVICE_URL`; ADR history was not edited.
- Exact-name search cannot detect readers outside this repository (for example devcontainer tooling
  reading `DEVCONTAINER`).
