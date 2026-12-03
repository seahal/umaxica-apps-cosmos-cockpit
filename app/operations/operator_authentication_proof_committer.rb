# typed: false
# frozen_string_literal: true

class OperatorAuthenticationProofCommitter
  Result = Data.define(:status, :attributes)
  REFUSED = Result.new(status: "not_active", attributes: {}.freeze)

  def self.call!(claims:)
    operation = claims.fetch("operation")
    return step_up_account_status(claims) if operation == "step_up_account_status"
    return REFUSED unless OperatorAuthenticationProofReceipt::OPERATIONS.include?(operation)

    OrgZenithRecord.connected_to(role: :writing) do
      Operator.transaction do
        expires_at = Time.zone.at(claims.fetch("exp"))
        next REFUSED unless OperatorAuthenticationProofReceipt.consume!(
          jti: claims.fetch("jti"), operation:, expires_at:,
        )

        now = Operator.database_now
        next REFUSED unless expires_at > now

        (operation == "credential_lookup") ? lookup(claims) : commit(claims, now)
      end
    end
  end

  def self.step_up_account_status(claims)
    OrgZenithRecord.connected_to(role: :writing) do
      next REFUSED unless claims.fetch("exp") > Operator.database_now.to_i

      operator = Operator.find_by(public_id: claims.fetch("sub"))
      next REFUSED unless operator&.sign_in_allowed? && operator.security_mode_advanced?

      Result.new(
        status: "verified", attributes: { sub: operator.public_id, security_mode_id: operator.security_mode_id },
      )
    end
  end

  def self.lookup(claims)
    passkey = OperatorPasskey.active.includes(:staff, :credential_record).find_by(
      webauthn_id: claims.fetch("credential_id"),
    )
    return REFUSED unless passkey&.staff&.sign_in_allowed? && passkey.credential_record

    Result.new(
      status: "credential", attributes: {
        sub: passkey.staff.public_id,
        credential_record: passkey.credential_record.credential_record_jwt,
        sign_count: passkey.sign_count,
      },
    )
  end

  def self.commit(claims, now)
    operator = Operator.lock.find_by(public_id: claims.fetch("sub"))
    return REFUSED unless operator&.sign_in_allowed?

    passkey = OperatorPasskey.active.lock.find_by(staff_id: operator.id, webauthn_id: claims.fetch("credential_id"))
    return REFUSED unless passkey && OperatorPasskeyCredentialRecord.exists?(operator_passkey_id: passkey.id)
    return REFUSED unless claims["user_verified"] == true && claims["user_present"] == true

    observed = claims.fetch("sign_count")
    stored = passkey.sign_count
    backup_eligible = passkey.backup_eligibility_eligible?
    return REFUSED unless ClientPasskeySignCountPolicy.accept?(backup_eligible:, stored:, observed:)

    passkey.update!(
      last_used_at: now, sign_count: ClientPasskeySignCountPolicy.stored_after(backup_eligible:, stored:, observed:),
    )
    Result.new(
      status: "verified",
      attributes: { sub: operator.public_id,
                    authentication_epoch: operator.authentication_epoch, },
    )
  end

  public_class_method :call!
  private_class_method :lookup, :commit, :step_up_account_status
end
