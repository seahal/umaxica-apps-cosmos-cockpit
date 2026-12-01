# typed: false
# frozen_string_literal: true

# Governance remains authoritative for account/credential status. Access proves the WebAuthn
# assertion; this operation rechecks the current account and credential before Auth may continue.
class ClientAuthenticationProofCommitter
  Result =
    Data.define(
      :status, :client_public_id, :credential_record, :sign_count, :registration_id, :user_handle, :deadline,
      :authentication_epoch, :security_mode_id, :credential_ref, :choices, :available_methods,
    ) do
      def initialize(security_mode_id: nil, credential_ref: nil, choices: nil, available_methods: nil, **attributes)
        super
      end
    end

  EmailDelivery = Data.define(:status, :contact_ref)
  SECRET_ACCOUNT_WINDOW = 1.minute
  private_constant :EmailDelivery, :SECRET_ACCOUNT_WINDOW

  public

  def self.call!(claims:)
    AppZenithRecord.connected_to(role: :writing) do
      case claims.fetch("operation")
      when "admission_account_status", "step_up_account_status" then admission_account_status!(claims)
      when "step_up_email_choices" then step_up_email_choices(claims)
      when "step_up_email_deliver" then deliver_step_up_email!(claims)
      when "step_up_totp_choices" then step_up_totp_choices(claims)
      when "step_up_totp_verify" then verify_step_up_totp!(claims)
      when "credential_lookup" then lookup!(claims)
      when "passkey_identity_lookup" then passkey_identity_lookup!(claims)
      when "credential_commit" then commit!(claims)
      when "email_authentication_lookup", "email_authentication_commit" then authenticate_email!(claims)
      when "secret_authentication" then authenticate_secret!(claims)
      when "social_authentication" then authenticate_social!(claims)
      when "registration_start" then registration_start!(claims)
      when "registration_cancellation" then cancel_registration!(claims)
      when "registration_credential" then registration_credential!(claims)
      else empty_result("unsupported")
      end
    end
  end
  public_class_method :call!

  # This read-only operation returns a fresh eligibility snapshot for each valid request.
  # A repeated request does not mutate account or authentication state.
  def self.admission_account_status!(claims)
    now = Client.database_now
    return empty_result("not_active") unless claims.fetch("exp") > now.to_i

    client = Client.find_by(public_id: claims.fetch("sub"))
    return empty_result("not_active") unless client&.sign_in_allowed?
    return empty_result("not_active") if client.withdrawal_in_progress? || client.client_withdrawal_flows.active.exists?

    methods = nil
    if claims.fetch("operation") == "step_up_account_status"
      return empty_result("not_active") unless client.security_mode_valid?

      methods = available_step_up_methods(client, now:)
    end

    Result.new(
      status: "verified", client_public_id: client.public_id, authentication_epoch: client.authentication_epoch,
      security_mode_id: client.security_mode_id, available_methods: methods,
      credential_record: nil, sign_count: nil, registration_id: nil, user_handle: nil, deadline: nil,
    )
  end
  private_class_method :admission_account_status!

  def self.available_step_up_methods(client, now:)
    methods = []
    passkeys = client.client_passkeys.active.where.associated(:credential_record)
    methods << "passkey" if passkeys.exists?(["client_passkeys.discard_at > ?", now])
    return methods unless client.security_mode_normal?

    if step_up_email_contacts(client).order(:id).limit(20).any? { |contact| contact.accessible?(now) }
      methods << "email_otp"
    end
    ClientTotpCredential.connection_class_for_self.connected_to(role: :writing) do
      methods << "totp" if step_up_totp_credentials(client).exists?
    end
    methods
  end
  private_class_method :available_step_up_methods

  def self.step_up_email_choices(claims)
    now = Client.database_now
    client = step_up_email_client(claims, now:)
    return empty_result("not_active") unless client

    choices =
      step_up_email_contacts(client).order(:id).limit(20).filter_map do |contact|
        next unless contact.accessible?(now)

        local, domain = contact.address.split("@", 2)
        [contact.public_id, "#{local.first}•••@#{domain}"]
      end
    empty_result("available").with(client_public_id: client.public_id, choices:)
  end
  private_class_method :step_up_email_choices

  def self.deliver_step_up_email!(claims)
    address =
      Client.transaction do
        now = Client.database_now
        client = step_up_email_client(claims, now:, lock: true)
        next unless client
        next unless consume_receipt!(claims, "step_up_email_deliver")

        contact = step_up_email_contacts(client).lock.find_by(public_id: claims.fetch("contact_ref"))
        next unless contact&.accessible?(now)
        next if contact.step_up_otp_locked_until && contact.step_up_otp_locked_until > now
        next if contact.step_up_otp_last_issued_at && contact.step_up_otp_last_issued_at > now - 60.seconds

        contact.update!(step_up_otp_last_issued_at: now)
        contact.address
      end
    return empty_result("not_active") unless address

    Email::App::StepUpMailer.with(address:, otp_code: claims.fetch("otp_code")).code.deliver_now
    empty_result("delivered")
  end
  private_class_method :deliver_step_up_email!

  def self.step_up_email_client(claims, now:, lock: false)
    return unless claims.fetch("exp") > now.to_i

    scope = lock ? Client.lock : Client.all
    client = scope.find_by(public_id: claims.fetch("sub"))
    return unless client&.sign_in_allowed? && client.security_mode_normal?
    return if client.withdrawal_in_progress? || client.client_withdrawal_flows.active.exists?

    client
  end
  private_class_method :step_up_email_client

  def self.step_up_email_contacts(client)
    ClientEmail.effective_binding.where(user_id: client.id, user_email_status_id: ClientEmailStatus::VERIFIED)
  end
  private_class_method :step_up_email_contacts

  def self.step_up_totp_choices(claims)
    return empty_result("not_active") unless claims.fetch("exp") > Client.database_now.to_i

    client = Client.find_by(public_id: claims.fetch("sub"))
    return empty_result("not_active") unless client&.sign_in_allowed? && client.security_mode_normal?
    return empty_result("not_active") if client.withdrawal_in_progress? || client.client_withdrawal_flows.active.exists?

    choices =
      ClientTotpCredential.connection_class_for_self.connected_to(role: :writing) do
        step_up_totp_credentials(client).order(:id).limit(ClientTotpCredential::MAX_TOTP_SLOTS)
          .pluck(:public_id, :title).map { |reference, title| [reference, title.to_s] }
      end
    empty_result("available").with(client_public_id: client.public_id, choices:)
  end
  private_class_method :step_up_totp_choices

  def self.step_up_totp_credentials(client)
    ClientTotpCredential.where(
      user_id: client.id, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
    )
  end
  private_class_method :step_up_totp_credentials

  def self.verify_step_up_totp!(claims)
    Client.transaction do
      now = Client.database_now
      next empty_result("not_active") unless claims.fetch("exp") > now.to_i
      next empty_result("not_active") unless consume_receipt!(claims, "step_up_totp_verify")

      client = Client.lock.find_by(public_id: claims.fetch("sub"))
      next empty_result("not_active") unless client&.sign_in_allowed? && client.security_mode_normal?
      next empty_result("not_active") if client.withdrawal_in_progress? || client.client_withdrawal_flows.active.exists?

      ClientTotpCredential.transaction do
        credential = ClientTotpCredential.lock.find_by(user_id: client.id, public_id: claims.fetch("credential_ref"))
        next empty_result("not_active") unless credential&.active?

        # Rows created before the runtime threshold change may carry a larger count.
        # Revoke those before a correct code can reset the old count.
        if credential.otp_attempts_count >= ClientTotpCredential::MAX_CONSECUTIVE_FAILURES
          credential.record_totp_failure!
          next empty_result("not_active")
        end

        timestamp = ROTP::TOTP.new(credential.private_key).verify(
          claims.fetch("otp_code"), at: now, after: credential.last_otp_at&.to_i,
        )
        unless timestamp
          credential.record_totp_failure!
          next empty_result("not_active")
        end

        credential.record_totp_success!(otp_at: timestamp)
        empty_result("verified").with(
          client_public_id: client.public_id, authentication_epoch: client.authentication_epoch,
          credential_ref: credential.public_id,
        )
      end
    end
  end
  private_class_method :verify_step_up_totp!

  def self.lookup!(claims)
    Client.transaction do
      unless consume_receipt!(claims, "credential_lookup")
        next empty_result("not_active")
      end

      passkey = ClientPasskey.includes(:user, :credential_record).find_by(webauthn_id: claims.fetch("credential_id"))
      now = Client.database_now
      unless claims.fetch("exp") > now.to_i && passkey && passkey.status_id == ClientPasskeyStatus::ACTIVE &&
          passkey.accessible?(now) &&
          passkey.user.sign_in_allowed? && passkey.credential_record
        next empty_result("not_active")
      end

      Result.new(
        status: "credential",
        client_public_id: passkey.user.public_id,
        credential_record: passkey.credential_record.credential_record_jwt,
        sign_count: passkey.sign_count,
        registration_id: nil, user_handle: nil, deadline: nil, authentication_epoch: nil,
      )
    end
  end
  private_class_method :lookup!

  def self.passkey_identity_lookup!(claims)
    Client.transaction do
      next empty_result("not_active") unless consume_receipt!(claims, "passkey_identity_lookup")

      identifier = claims.fetch("identifier")
      resolved = ClientSecretIdentityResolverQuery.call(identifier:)
      next empty_result("not_active") unless resolved

      now = Client.database_now
      next empty_result("not_active") unless claims.fetch("exp") > now.to_i

      client = Client.lock.find_by(id: resolved.id)
      next empty_result("not_active") unless client&.sign_in_allowed?
      next empty_result("not_active") if client.withdrawal_in_progress? || client.client_withdrawal_flows.active.exists?

      current_binding = ClientSecretIdentityResolverQuery.call(identifier:, client:, at: now)
      next empty_result("not_active") unless current_binding&.id == client.id

      Result.new(
        status: "resolved", client_public_id: client.public_id, credential_record: nil,
        sign_count: nil, registration_id: nil, user_handle: nil, deadline: nil, authentication_epoch: nil,
      )
    end
  end
  private_class_method :passkey_identity_lookup!

  def self.commit!(claims)
    Client.transaction do
      unless consume_receipt!(claims, "credential_commit")
        next empty_result("not_active")
      end

      client = Client.lock.find_by(public_id: claims.fetch("sub"))
      passkey = client && ClientPasskey.lock.find_by(webauthn_id: claims.fetch("credential_id"), user_id: client.id)
      now = Client.database_now
      unless claims.fetch("exp") > now.to_i && client&.sign_in_allowed? &&
          passkey&.status_id == ClientPasskeyStatus::ACTIVE && passkey.accessible?(now) &&
          claims.fetch("user_verified") == true && claims.fetch("user_present") == true
        next empty_result("not_active")
      end

      observed_sign_count = claims.fetch("sign_count")
      backup_eligible = passkey.backup_eligibility_eligible?
      unless ClientPasskeySignCountPolicy.accept?(
        backup_eligible:, stored: passkey.sign_count, observed: observed_sign_count,
      )
        next empty_result("not_active")
      end

      attributes = { last_used_at: now, uv_verified_at: now }
      attributes[:sign_count] = ClientPasskeySignCountPolicy.stored_after(
        backup_eligible:, stored: passkey.sign_count, observed: observed_sign_count,
      )
      passkey.update!(attributes)
      Result.new(
        status: "verified", client_public_id: client.public_id, credential_record: nil,
        sign_count: nil, registration_id: nil, user_handle: nil, deadline: nil,
        authentication_epoch: client.authentication_epoch,
      )
    end
  end
  private_class_method :commit!

  def self.authenticate_email!(claims)
    operation = claims.fetch("operation")
    digest = IdentifierBlindIndex.bidx_for_email(claims.fetch("email"), realm: "app")
    return empty_result("not_active") unless digest

    Client.transaction do
      next empty_result("not_active") unless consume_receipt!(claims, operation)

      addresses = ClientEmail.effective_binding.where(address_digest: digest)
      addresses = addresses.where(public_id: claims.fetch("contact_ref")) if operation == "email_authentication_commit"
      client_id = addresses.pick(:user_id)
      client = Client.lock.find_by(id: client_id) if client_id
      address = addresses.lock.find_by(user_id: client_id) if client&.sign_in_allowed?
      now = Client.database_now
      unless address&.user_email_status_id == ClientEmailStatus::VERIFIED && address.accessible?(now) &&
          claims.fetch("exp") > now.to_i
        next empty_result("not_active")
      end
      if operation == "email_authentication_lookup"
        next EmailDelivery.new(status: "deliverable", contact_ref: address.public_id)
      end

      Result.new(
        status: "verified", client_public_id: client.public_id, credential_record: nil,
        sign_count: nil, registration_id: nil, user_handle: nil, deadline: nil,
        authentication_epoch: client.authentication_epoch,
      )
    end
  end
  private_class_method :authenticate_email!

  def self.authenticate_secret!(claims)
    cutoff = ENV["APP_SECRET_SIGN_IN_REISSUE_CUTOFF"]
    return empty_result("not_active") unless cutoff

    issued_after = Time.iso8601(cutoff)
    Client.transaction do
      next empty_result("not_active") unless consume_receipt!(claims, "secret_authentication")

      identifier = claims.fetch("identifier")
      resolved = ClientSecretIdentityResolverQuery.call(identifier:)
      next empty_result("not_active") unless resolved

      client = Client.lock.find_by(id: resolved.id)
      now = Client.database_now
      unless client&.sign_in_allowed? && claims.fetch("exp") > now.to_i &&
          ClientSecretIdentityResolverQuery.call(identifier:, client:, at: now)
        next empty_result("not_active")
      end
      if ClientSecretCredential.exists?(claim_sign_in_flow_ref: claims.fetch("authorization_ref"))
        next empty_result("not_active")
      end

      candidates = ClientSecretCredential.available_at(now).where(client:).where(created_at: issued_after..)
        .order(:id).limit(ClientSecretCredential::MAX_PER_CLIENT + 1).to_a
      if candidates.size > ClientSecretCredential::MAX_PER_CLIENT
        next empty_result("not_active")
      end
      next empty_result("not_active") if candidates.empty?

      consumption = consume_secret_credential!(candidates:, client:, claims:)
      record_secret_failure!(client) if consumption == :mismatch
      next empty_result("not_active") unless consumption == :consumed

      Result.new(
        status: "verified", client_public_id: client.public_id, credential_record: nil,
        sign_count: nil, registration_id: nil, user_handle: nil, deadline: nil,
        authentication_epoch: client.authentication_epoch,
      )
    end
  rescue ArgumentError, ActiveRecord::RecordNotUnique
    empty_result("not_active")
  end
  private_class_method :authenticate_secret!

  def self.consume_secret_credential!(candidates:, client:, claims:)
    secret = claims.fetch("secret")
    matched_credential = candidates.find { |credential| credential.matches_secret?(secret) }
    return :mismatch unless matched_credential

    consumed = matched_credential.consume_for_authentication!(
      client:, secret:, authorization_ref: claims.fetch("authorization_ref"),
      ceremony_id: claims.fetch("ceremony_id"), operation_id: claims.fetch("request_id"),
      expires_at: Time.zone.at(claims.fetch("exp")),
    )
    consumed ? :consumed : :unavailable
  end
  private_class_method :consume_secret_credential!

  # Account failures count only actual mismatches. This counter does not throttle comparisons;
  # independent identifier and IP limits remain the guessing-rate controls.
  def self.record_secret_failure!(client)
    store = Rails.configuration.x.rate_limit.fetch(:store)
    RateLimit::RequiredCounter.new(store).increment(
      "base_app:secret_authentication:client:#{client.id}", 1, expires_in: SECRET_ACCOUNT_WINDOW,
    )
  end
  private_class_method :record_secret_failure!

  def self.authenticate_social!(claims)
    proof = ClientRegistrationSocialProof.from_claims(claims)
    return empty_result("not_active") unless proof

    Client.transaction do
      unless consume_receipt!(claims, "social_authentication")
        next empty_result("not_active")
      end

      identity_scope = ClientExternalIdentity.effective_binding.where(
        provider: proof.provider, issuer: proof.issuer, subject: proof.subject, audience: proof.audience,
      )
      # Take the account lock first, then reload and lock the exact binding.
      client_id = identity_scope.pick(:client_id)
      client = Client.lock.find_by(id: client_id) if client_id
      identity = identity_scope.lock.find_by(client_id:) if client&.sign_in_allowed?
      now = Client.database_now
      unless identity&.active? && claims.fetch("exp") > now.to_i
        next empty_result("not_active")
      end

      identity.update!(last_authenticated_at: now)
      Result.new(
        status: "verified", client_public_id: client.public_id, credential_record: nil,
        sign_count: nil, registration_id: nil, user_handle: nil, deadline: nil,
        authentication_epoch: client.authentication_epoch,
      )
    end
  end
  private_class_method :authenticate_social!

  def self.registration_start!(claims)
    answer = ClientRegistrationStartCommitter.call!(
      claims:,
      browser_secret_digest: nil,
      new_browser_secret_digest: claims.fetch("browser_digest"),
    )
    registration = answer.registration
    Result.new(
      status: answer.reason.to_s,
      client_public_id: registration&.public_id,
      credential_record: nil,
      sign_count: nil,
      registration_id: registration&.public_id,
      user_handle: registration&.webauthn_user_handle,
      deadline: registration&.deadline_at&.to_i,
      authentication_epoch: nil,
    )
  end
  private_class_method :registration_start!

  def self.cancel_registration!(claims)
    answer = ClientRegistrationCancellationCommitter.call!(
      claims:, browser_secret_digest: claims.fetch("browser_digest"),
    )
    empty_result(answer.reason.to_s)
  end
  private_class_method :cancel_registration!

  def self.registration_credential!(claims)
    answer = ClientRegistrationCredentialCommitter.call!(
      claims:, browser_secret_digest: claims.fetch("browser_digest"),
    )
    Result.new(
      status: answer.reason.to_s,
      client_public_id: answer.completion&.client&.public_id,
      credential_record: nil,
      sign_count: nil,
      registration_id: answer.registration&.public_id,
      user_handle: nil,
      deadline: nil,
      # A replay must not gain the current epoch after the completed account is revoked.
      authentication_epoch: (ClientRegistrationAccountCreator::INITIAL_AUTHENTICATION_EPOCH if answer.completion),
    )
  end
  private_class_method :registration_credential!

  def self.empty_result(status)
    Result.new(
      status:, client_public_id: nil, credential_record: nil, sign_count: nil, registration_id: nil, user_handle: nil,
      deadline: nil, authentication_epoch: nil,
    )
  end
  private_class_method :empty_result

  def self.consume_receipt!(claims, operation)
    ClientAuthenticationProofReceipt.consume!(
      jti: claims.fetch("jti"), operation:, expires_at: Time.zone.at(claims.fetch("exp")),
    )
  end
  private_class_method :consume_receipt!
end
