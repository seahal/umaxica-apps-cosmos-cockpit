# frozen_string_literal: true

require "test_helper"

class AuthMethodGuardTest < ActiveSupport::TestCase
  fixtures :client_email_statuses, :client_telephone_statuses, :client_totp_credential_statuses,
           :operator_passkey_statuses

  test "verified email removal is refused until another sign-in and step-up method remains" do
    client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL)
    now = Client.database_now
    email = ClientEmail.create!(
      user: client,
      address: "auth-guard-#{SecureRandom.uuid}@example.com",
      user_email_status_id: ClientEmailStatus::VERIFIED,
      binding_finalized_at: now,
    )

    assert_not AuthMethodGuard.can_remove_email?(client, email)

    passkey = client.client_passkeys.create!(
      webauthn_id: SecureRandom.uuid,
      public_key: "email-removal-fallback",
      uv_verified_at: now,
    )

    assert_not AuthMethodGuard.can_remove_email?(client, email)
    client.client_telephones.create!(
      number: "+819012345679",
      user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED,
      binding_finalized_at: now,
    )

    assert_not AuthMethodGuard.can_remove_email?(client, email)

    ClientPasskeyCredentialRecord.create!(
      client_passkey: passkey, credential_record_jwt: "signed-fixture",
      credential_record_digest: SecureRandom.hex(32), version: 1, created_at: Client.database_now,
    )

    assert AuthMethodGuard.can_remove_email?(client, email)
  end

  test "contact and passkey removal cannot leave Secret as the only sign-in path" do
    client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL)
    now = Client.database_now
    telephone = ClientTelephone.create!(
      user: client,
      number: "+819012345678",
      user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED,
      binding_finalized_at: now,
    )
    issuance = ClientSecretIssuance.create!(
      client: client,
      origin_operation_id: SecureRandom.uuid,
      origin: "manual",
      attempt_number: 1,
      browser_session_ref: "telephone-guard-session",
      planned_count: 1,
      expires_at: now + 5.minutes,
      presented_at: now - 1.minute,
      confirmed_at: now,
    )
    ClientSecretCredential.create!(
      client: client,
      issuance: issuance,
      name: "Telephone-bound secret",
      password_digest: Argon2::Password.create("0123456789abcdef0123456789abcdef"),
      confirmed_at: now,
    )

    email = client.client_emails.create!(
      address: "secret-only-#{SecureRandom.uuid}@example.com",
      user_email_status_id: ClientEmailStatus::VERIFIED,
      binding_finalized_at: now,
    )

    assert_not AuthMethodGuard.can_remove_email?(client, email)
    email.release_binding!

    passkey = client.client_passkeys.create!(
      webauthn_id: SecureRandom.uuid, public_key: "secret-only-fallback", uv_verified_at: now,
    )
    ClientPasskeyCredentialRecord.create!(
      client_passkey: passkey, credential_record_jwt: "signed-fixture",
      credential_record_digest: SecureRandom.hex(32), version: 1, created_at: now,
    )

    assert_equal [:passkey], AuthenticationCredentialInventory.call(client).sign_in_methods
    assert_not AuthMethodGuard.can_remove_telephone?(client, telephone)
    assert_not AuthMethodGuard.can_remove_passkey?(client, passkey)
  end

  test "TOTP removal is refused until another step-up method remains" do
    client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL)
    now = Client.database_now
    totp = ClientTotpCredential.create!(
      user: client,
      user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      private_key: ROTP::Base32.random_base32,
    )

    assert_not AuthMethodGuard.can_remove_totp?(client, totp)

    client.client_passkeys.create!(
      webauthn_id: SecureRandom.uuid,
      public_key: "totp-removal-fallback",
      uv_verified_at: now,
    )

    assert AuthMethodGuard.can_remove_totp?(client, totp)
  end

  test "external identity removal is refused until another sign-in method remains" do
    client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL)
    identity = ClientExternalIdentity.create!(
      client: client,
      provider: "google",
      issuer: "https://accounts.google.com",
      subject: "auth-guard-#{SecureRandom.uuid}",
      audience: "google-client-id",
      verification_authority: "omniauth-google-oauth2",
      verified_at: Time.current,
    )

    assert_not AuthMethodGuard.can_remove_external_identity?(client, identity)

    passkey = client.client_passkeys.create!(
      webauthn_id: SecureRandom.uuid,
      public_key: "external-identity-removal-fallback",
      uv_verified_at: Client.database_now,
    )

    assert_not AuthMethodGuard.can_remove_external_identity?(client, identity)
    client.client_telephones.create!(
      number: "+819012345680",
      user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED,
      binding_finalized_at: Client.database_now,
    )

    assert_not AuthMethodGuard.can_remove_external_identity?(client, identity)

    ClientPasskeyCredentialRecord.create!(
      client_passkey: passkey, credential_record_jwt: "signed-fixture",
      credential_record_digest: SecureRandom.hex(32), version: 1, created_at: Client.database_now,
    )

    assert AuthMethodGuard.can_remove_external_identity?(client, identity)
  end

  test "App passkey removal counts only email eligible for the live step-up picker" do
    client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL)
    email = ClientEmail.create!(
      user: client, address: "auth-guard-#{SecureRandom.uuid}@example.com",
      user_email_status_id: ClientEmailStatus::VERIFIED_WITH_SIGN_UP,
      binding_finalized_at: Client.database_now,
    )

    assert_not_includes AuthenticationCredentialInventory.call(client, for_app_passkey_removal: true)
      .usable_step_up_capabilities, :email_otp

    assert_empty AuthenticationCredentialInventory.call(client).contact_identifiers
    assert_empty AuthenticationCredentialInventory.call(client).sign_in_methods
    assert_nil ClientSecretIdentityResolverQuery.call(identifier: email.address, client:)
    assert_not AuthMethodGuard.can_remove_email?(client, email)

    email.update!(user_email_status_id: ClientEmailStatus::VERIFIED)

    assert_equal client, ClientSecretIdentityResolverQuery.call(identifier: email.address, client:)

    assert_includes AuthenticationCredentialInventory.call(client, for_app_passkey_removal: true)
      .usable_step_up_capabilities, :email_otp
  end

  test "ADVANCED clients count only passkeys before their discard deadline" do
    client = Client.create!(security_mode_id: SecurityModeConfigurable::ADVANCED)
    now = ClientPasskey.database_now
    deadline = now + 1.hour
    passkeys =
      3.times.map do
        client.client_passkeys.create!(
          webauthn_id: SecureRandom.uuid, public_key: "advanced-removal-key",
          uv_verified_at: now,
        )
      end
    passkeys.last.update!(discard_at: deadline)

    ClientPasskey.stub(:database_now, deadline - 1.second) do
      assert AuthMethodGuard.can_remove_passkey?(client, passkeys.first)
    end

    [deadline, deadline + 1.second].each do |time|
      ClientPasskey.stub(:database_now, time) do
        assert_not AuthMethodGuard.can_remove_passkey?(client, passkeys.first)
      end
    end
  end

  test "App passkey inventory counts TOTP only when the live step-up flow accepts the account and credential" do
    client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    totp = ClientTotpCredential.create_for_user!(
      user: client, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      title: "Authenticator", private_key: ROTP::Base32.random_base32,
    )

    assert_includes AuthenticationCredentialInventory.call(client, for_app_passkey_removal: true)
      .usable_step_up_capabilities, :totp

    client.reload.update!(status_id: ClientStatus::RESERVED)

    assert_not_includes AuthenticationCredentialInventory.call(client, for_app_passkey_removal: true)
      .usable_step_up_capabilities, :totp

    client.update!(status_id: ClientStatus::ACTIVE)
    totp.update!(user_identity_totp_credential_status_id: ClientTotpCredentialStatus::REVOKED)

    assert_not_includes AuthenticationCredentialInventory.call(client, for_app_passkey_removal: true)
      .usable_step_up_capabilities, :totp
  end

  test "NORMAL last App passkey requires recent social sign-in for the same session and usable TOTP" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    now = Client.database_now.change(usec: 0)
    identity = ClientExternalIdentity.create!(
      client: actor, provider: "google", issuer: "https://accounts.google.com",
      subject: SecureRandom.uuid, audience: "google-client", verification_authority: "omniauth-google-oauth2",
      verified_at: now, last_authenticated_at: now,
    )
    passkey = actor.client_passkeys.create!(
      webauthn_id: SecureRandom.uuid, public_key: "social-fallback-test", uv_verified_at: now,
    )
    ClientPasskeyCredentialRecord.create!(
      client_passkey: passkey, credential_record_jwt: "signed fixture",
      credential_record_digest: SecureRandom.hex(32), version: 1, created_at: now,
    )
    coordinates = {
      issuer: "https://visa.example.test", realm: RpBaseAppSession::REALM, client_id: RpBaseAppSession::CLIENT_ID,
    }
    rp_identity = RpBaseAppIdentityBinding.create!(
      **coordinates, principal: RpBaseAppPrincipal.create!, subject: actor.public_id,
    )
    anchor = RpBaseAppOpSessionBinding.create!(**coordinates, identity_binding: rp_identity, sid: SecureRandom.uuid)
    rp_session = RpBaseAppSession.create!(op_session_binding: anchor, absolute_expires_at: now + 1.hour)
    evidence = RpBaseAppSessionAuthenticationEvidence.create!(
      rp_session:, acr: "urn:umaxica:base:normal", amr: ["google"], auth_time: now.to_i,
      id_token_jti_digest: SecureRandom.hex(32), authentication_context: AuthenticationContextValue::NORMAL_KEY,
    )

    assert_not AuthMethodGuard.can_remove_passkey?(actor, passkey, app_session: rp_session)

    ClientTotpCredential.create_for_user!(
      user: actor, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      title: "Authenticator", private_key: ROTP::Base32.random_base32,
    )

    assert_not AuthMethodGuard.can_remove_passkey?(actor, passkey)

    [299, 300, 301].each do |age|
      Client.stub(:database_now, now + age.seconds) do
        assert_equal age == 299, AuthMethodGuard.can_remove_passkey?(actor, passkey, app_session: rp_session)
      end
    end

    evidence.update!(amr: ["passkey"])

    assert_not AuthMethodGuard.can_remove_passkey?(actor, passkey, app_session: rp_session.reload)

    evidence.update!(amr: ["google"])
    identity.update!(state: "consent_revoked")

    assert_not AuthMethodGuard.can_remove_passkey?(actor, passkey, app_session: rp_session.reload)

    ClientExternalIdentity.create!(
      client: actor, provider: "apple", issuer: "https://appleid.apple.com",
      subject: SecureRandom.uuid, audience: "apple-client", verification_authority: "omniauth-apple",
      verified_at: now, last_authenticated_at: now,
    )
    evidence.update!(amr: ["apple"])

    assert AuthMethodGuard.can_remove_passkey?(actor, passkey, app_session: rp_session)

    anchor.revoke!

    assert_not AuthMethodGuard.can_remove_passkey?(actor, passkey, app_session: rp_session)
  end

  test "ADVANCED operators keep two active passkeys after a proposed removal" do
    operator = Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED)
    now = Operator.database_now
    passkeys =
      2.times.map do
        OperatorPasskey.create!(
          staff: operator,
          webauthn_id: SecureRandom.uuid,
          public_key: "advanced-removal-#{SecureRandom.uuid}",
          uv_verified_at: now,
        )
      end

    assert_not AuthMethodGuard.can_remove_passkey?(operator, passkeys.first)

    last_passkey = OperatorPasskey.create!(
      staff: operator,
      webauthn_id: SecureRandom.uuid,
      public_key: "advanced-removal-#{SecureRandom.uuid}",
      uv_verified_at: now,
    )

    assert AuthMethodGuard.can_remove_passkey?(operator, last_passkey)
  end
end
