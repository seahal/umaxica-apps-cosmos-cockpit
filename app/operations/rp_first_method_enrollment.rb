# frozen_string_literal: true

class RpFirstMethodEnrollment
  METHODS = %w(email totp telephone).freeze
  # `addition` registers a further TOTP or replaces an email or telephone after Step-Up.
  PURPOSES = %w(first_method addition).freeze
  # An attempt that reached `proved` and then failed its Base completion is never handed out
  # again: reissuing it would let Access answer "already verified" without a new code (AC-9).
  REUSABLE_STATES = %w(issued admitted).freeze
  OPEN_STATES = %w(issued admitted proved).freeze
  LIFETIME = 10.minutes

  class << self
    public

    def issue(actor:, session:, method:, browser_binding:, purpose: "first_method")
      return unless valid_caller?(actor, session, method, browser_binding) && valid_purpose?(purpose, method)

      with_authority(actor, session.public_id, purpose:) do
        now = ClientFirstMethodEnrollment.database_now
        next unless eligible?(actor, purpose, now:)

        browser_digest = digest(browser_binding)
        scope = ClientFirstMethodEnrollment.where(
          client: actor, rp_session_ref: session.public_id, method_name: method, browser_digest:, purpose:,
        )
        existing = scope.where(expires_at: now..).where(state: REUSABLE_STATES).order(:id).last
        next attempt_reference(existing.public_id) if existing && existing.expires_at > now
        next if purpose == "addition" && method == "totp" && !totp_slot_available?(actor, now:)

        public_id = PublicId.generate
        reference = attempt_reference(public_id)
        scope.create!(
          public_id:, attempt_digest: digest(reference), result_digest: digest(result_reference(reference)),
          expires_at: now + LIFETIME, state: "issued", payload: "{}",
        )
        reference
      end
    end

    ADMISSIONS = {
      "first_method_admission" => "first_method",
      "settings_totp_admission" => "addition",
      "settings_email_admission" => "addition",
      "settings_telephone_admission" => "addition",
    }.freeze
    CANDIDATES = {
      "first_email_candidate" => ["email", "first_method"],
      "first_totp_candidate" => ["totp", "first_method"],
      "settings_totp_candidate" => ["totp", "addition"],
      "settings_email_candidate" => ["email", "addition"],
      "settings_telephone_candidate" => ["telephone", "addition"],
    }.freeze

    def exchange(claims:)
      reference = claims.fetch("attempt_ref")
      operation = claims.fetch("operation")
      method, purpose = operation_binding(operation, claims)
      enrollment = ClientFirstMethodEnrollment.find_by(attempt_digest: digest(reference), method_name: method)
      return unless enrollment&.purpose == purpose

      actor = Client.find(enrollment.client_id)
      with_authority(actor, enrollment.rp_session_ref, purpose: enrollment.purpose) do
        enrollment.lock!
        now = ClientFirstMethodEnrollment.database_now
        next unless enrollment.expires_at > now && eligible?(actor, enrollment.purpose, now:)

        if ADMISSIONS.key?(operation)
          next unless enrollment.admit!(claims.fetch("cer"))

          { "sub" => actor.public_id, "deadline" => enrollment.expires_at.to_i }
        else
          next unless claims.fetch("sub") == actor.public_id

          fields =
            case method
            when "email" then claims.slice("email")
            when "telephone" then claims.slice("telephone")
            else claims.slice("totp_seed", "totp_at")
            end
          next unless enrollment.prove!(claims.fetch("cer"), fields)

          { "result_ref" => result_reference(reference) }
        end
      end
    end

    # Returns the completed attempt's purpose, or false when nothing may be committed.
    def complete(actor:, session:, method:, browser_binding:, reference:)
      return false unless valid_caller?(actor, session, method, browser_binding) &&
        reference.is_a?(String) && /\A[0-9a-f]{64}\z/.match?(reference)

      purpose = ClientFirstMethodEnrollment.find_by(result_digest: digest(reference))&.purpose
      return false unless PURPOSES.include?(purpose)

      with_authority(actor, session.public_id, purpose:) do
        enrollment = ClientFirstMethodEnrollment.lock.find_by(
          client: actor, rp_session_ref: session.public_id, method_name: method, purpose:,
          browser_digest: digest(browser_binding), result_digest: digest(reference),
        )
        now = ClientFirstMethodEnrollment.database_now
        next false unless enrollment && enrollment.expires_at > now
        next purpose if enrollment.state == "completed"
        next false unless enrollment.state == "proved" && eligible?(actor, purpose, now:)

        fields = JSON.parse(enrollment.payload).fetch("candidate")
        credential =
          case method
          when "email"
            FirstEmailCredentialWriter.call!(actor:, email: fields.fetch("email"), operation_ref: enrollment.public_id)
          when "telephone"
            FirstTelephoneCredentialWriter.call!(
              actor:, telephone: fields.fetch("telephone"), operation_ref: enrollment.public_id,
            )
          else
            FirstTotpCredentialWriter.call!(
              actor:, totp_seed: fields.fetch("totp_seed"), totp_at: fields.fetch("totp_at"),
              operation_ref: enrollment.public_id,
            )
          end
        next false unless credential

        enrollment.complete!(credential.public_id)
        purpose
      rescue ClientTotpCredential::SlotLimitExceeded
        false
      end || false
    end

    private

    def valid_purpose?(purpose, method)
      return false if method == "telephone" && purpose != "addition"

      PURPOSES.include?(purpose)
    end

    # A first-method attempt needs bootstrap eligibility; an addition needs an existing Step-Up
    # method, so the two can never complete each other's attempts.
    def eligible?(actor, purpose, now:)
      case purpose
      when "first_method" then StepUpBootstrapEligibilityQuery.call(actor:)
      when "addition" then !StepUpBootstrapEligibilityQuery.call(actor:)
      else raise ArgumentError, "Unknown first-method purpose"
      end
    end

    # Slot-consuming credentials plus open addition attempts stay within the lifecycle ADR limit.
    def totp_slot_available?(actor, now:)
      used = ClientTotpCredential.slot_consuming.where(user_id: actor.id).count
      pending = ClientFirstMethodEnrollment.where(
        client: actor, purpose: "addition", state: OPEN_STATES, expires_at: now..,
      ).count
      used + pending < ClientTotpCredential::MAX_TOTP_SLOTS
    end

    def valid_caller?(actor, session, method, browser_binding)
      actor.is_a?(Client) && actor.persisted? && session.is_a?(RpBaseAppSession) && session.persisted? &&
        METHODS.include?(method) && browser_binding.is_a?(String) && /\A[A-Za-z0-9_-]{43}\z/.match?(browser_binding)
    end

    # Hold the RP binding and session locks until the Zenith credential and receipt commit together.
    def with_authority(actor, session_ref, purpose:)
      RpBaseAppRecord.connected_to(role: :writing) do
        RpBaseAppRecord.transaction do
          AppZenithRecord.connected_to(role: :writing) do
            actor.with_lock do
              allowed_mode = actor.security_mode_id == SecurityModeConfigurable::NORMAL ||
                (purpose == "addition" && actor.security_mode_advanced?)
              next unless actor.login_allowed? && actor.access_enabled? && !actor.deactivated? && allowed_mode

              next unless live_session_for?(actor, session_ref, purpose:)

              yield
            end
          end
        end
      end
    end

    def live_session_for?(actor, reference, purpose:)
      session = RpBaseAppSession.find_by(public_id: reference)
      return false unless session

      binding = RpBaseAppOpSessionBinding.includes(identity_binding: :principal).lock.find_by(
        id: session.op_session_binding_id,
      )
      session.lock!
      return false unless binding && session.op_session_binding_id == binding.id &&
        session.active?(now: RpBaseAppRecord.database_now) &&
        (purpose == "addition" || session.first_method_bootstrap_allowed?(actor:))

      identity = binding.identity_binding
      identity && !identity.principal.disabled_at && binding.issuer == identity.issuer &&
        identity.client_id == RpBaseAppSession::CLIENT_ID && identity.realm == RpBaseAppSession::REALM &&
        OidcSubject.accepted_for(actor).include?(identity.subject)
    end

    def attempt_reference(public_id)
      key = Rails.application.key_generator.generate_key("base-app-first-method-attempt-v1", 32)
      Base64.urlsafe_encode64(OpenSSL::HMAC.digest("SHA256", key, public_id), padding: false)
    end

    def result_reference(reference)
      key = Rails.application.key_generator.generate_key("base-app-first-method-result-v1", 32)
      OpenSSL::HMAC.hexdigest("SHA256", key, reference)
    end

    def operation_binding(operation, claims)
      if ADMISSIONS.key?(operation)
        method =
          case operation
          when "settings_totp_admission" then "totp"
          when "settings_email_admission" then "email"
          when "settings_telephone_admission" then "telephone"
          else claims.fetch("method")
          end
        return [method, ADMISSIONS.fetch(operation)]
      end

      CANDIDATES.fetch(operation)
    end

    def digest(value) = Digest::SHA256.digest(value)
  end
end
