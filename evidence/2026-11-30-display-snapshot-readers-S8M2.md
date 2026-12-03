# Display Snapshot reader verification

The checks used uncommitted Phase 1 changes in three worktrees.

| Repository | HEAD                                       |
| ---------- | ------------------------------------------ |
| Governance | `f5584d1eff0d723117353e2ea97db59dc0e215e8` |
| Access     | `74fb23889174d30fb4ee2c61249a5975f142b777` |
| Sphere     | `720ed5eecf2f3a6af194d3fae6029a661ea741dc` |

- Governance `bundle exec ruby test/lib/display_snapshot_codec_test.rb` passed with 6 runs and 36
  assertions. It covers purpose, signature, realm, expiry, display-field allowlisting, default
  resolution, and request-local overlays.
- Access
  `bin/rails test test/controllers/auth/step_up_passkeys_test.rb test/controllers/visa/app/sign/in/resolutions_controller_test.rb`
  passed with 14 runs and 128 assertions. The new Auth and Visa assertions exercise existing
  admitted browser routes, localized presentation, theme application, and the absence of Preference
  SQL in those requests.
- Sphere `bin/rails test test/integration/warp_display_snapshot_test.rb` passed with 2 runs and 16
  assertions. Both Warp hosts rendered the snapshot and invalid-token fallback. The SQL checks
  excluded Preference storage access.
- A command-line interoperability check issued App and Org tokens with Governance's codec, then
  verified them with each reader's installed Ruby bundle and the corresponding public key. Access
  App, Access Org, Sphere App, and Sphere Org all accepted the correct signed token at age 299
  seconds, rejected it at age 300 seconds and under another realm, and applied explicit region and
  theme request overrides. Generated keys and tokens remained in the test processes.
- Scoped `bin/rubocop` passed for the Governance snapshot and lifecycle changes, the Access reader
  and request tests, and the Sphere reader and request tests. Scoped `erb_lint` passed on 33 Access
  templates and 4 Warp layouts. `git diff --check` passed in all three worktrees.

## Runtime observations

The first direct Governance request command lacked `PUBLIC_BASE_SERVICE_URL` and stopped at boot.
The configured Governance acceptance rerun is recorded with the Base verification.

Access used its existing independent test Unix socket. Sphere's configured socket was initially
absent. Disposable PostgreSQL and Valkey containers used locally cached images and an isolated
socket target. A fresh schema-load attempt left ten existing Core App migrations pending. Recreating
the disposable test cluster and running `RAILS_ENV=test bin/rails db:create db:migrate` resolved the
pending migrations and allowed the Warp tests to pass. The temporary socket link was removed and no
Sphere database files changed.

These results cover local request behavior and the wire contract. They do not verify deployed
signing-key provisioning or live browser cookie delivery between production hosts.
