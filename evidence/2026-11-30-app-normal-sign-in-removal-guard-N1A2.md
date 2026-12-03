# App NORMAL Sign-In and Removal Guard Verification

Cockpit HEAD: `f5584d1eff0d723117353e2ea97db59dc0e215e8`. Access HEAD:
`74fb23889174d30fb4ee2c61249a5975f142b777`. Both local worktrees already contained unrelated edits.
Results include the scoped uncommitted implementation and regression tests.

| Scope   | Rails test result                              | Evidence                                                                                                                                                                                                                                                                    |
| ------- | ---------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Access  | 36 runs, 179 assertions, no failures or errors | Identifier resolver, passkey options and verification controllers, signed H3 credential and real test-authenticator assertions after email or telephone selection, refusal of a different owner, Google and Apple callback controllers                                      |
| Cockpit | 96 runs, 754 assertions, no failures or errors | Signed identity lookup for both statuses on both contact types, signed Google and Apple authentication proofs with zero contacts, social unlink and passkey removal safeguards, inventory deadline and TOTP/social policies, and passkey registration and settings coverage |

Used `direnv exec . bin/rails test <target files>` and
`direnv exec . bin/rubocop --cache false <changed Ruby files>` in each checkout. RuboCop passed for
five Access and eight Cockpit Ruby files. The matching-Secret-after-failures assertion in the
Cockpit proof tests was aligned with the already accepted November 23 credential non-disclosure
amendment. No Secret production behavior changed.

The suites exercise both sides of the signed API boundary locally. They do not run a live
Google/Apple exchange or a browser session spanning deployed services. The existing email and
telephone deletion endpoints still report unavailable. Their underlying guard rules are covered
directly.
