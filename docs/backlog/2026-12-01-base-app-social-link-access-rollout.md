# Complete Base App Google and Apple linking in Access

Status: open. Separate from Base App identity registration restoration.

- Access owns the OmniAuth callbacks and provider credential configuration. Verify that each
  provider returns a result bound to the originating Base App link attempt and principal.
- Verify the existing Cockpit start, preparation and completion handoff with Access for both
  providers, including cancellation, failure and replay.
- After successful verification, coordinate the operator change to `base_app_google_link_available`
  and `base_app_apple_link_available` for the verified providers. Leave each flag off if its flow is
  not ready. No flags were changed by this work.
