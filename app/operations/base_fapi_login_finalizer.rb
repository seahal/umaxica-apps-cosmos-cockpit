# typed: false
# frozen_string_literal: true

# Commits a verified exchange and its exact attempt-to-session link together.
class BaseFapiLoginFinalizer
  Result = Data.define(:session, :return_path, :completion, :review_values)
  SESSION_MODELS = {
    app: [RpBaseAppSession, RpBaseAppOpSessionBinding, RpBaseAppOpSessionTombstone,
          RpBaseAppSessionRefreshToken,].freeze,
    org: [RpBaseOrgSession, RpBaseOrgOpSessionBinding, RpBaseOrgOpSessionTombstone,
          RpBaseOrgSessionRefreshToken,].freeze,
  }.freeze

  ACCOUNTS = {
    app: [Client, ClientChronicle, ClientChronicleEvent::LOGGED_IN, ClientChronicleEvent::LOGIN_FAILED].freeze,
    org: [Operator, OperatorChronicle, OperatorChronicleEvent::LOGGED_IN, OperatorChronicleEvent::LOGIN_FAILED].freeze,
  }.freeze

  class Refused < StandardError; end

  def initialize(origin:, realm: :app, visa: BaseFapiVisaClient.new(origin:, realm:))
    @origin = origin
    @realm = realm
    @account_model, @chronicle_model, @login_event, @login_failed_event = ACCOUNTS.fetch(realm)
    @attempt_model = RpLoginAttemptPersistence.model_for(realm)
    @session_model, @binding_model, @tombstone_model, @refresh_model = SESSION_MODELS.fetch(realm)
    @visa = visa
  end

  public

  def call(exchange:, handle:, session_public_id:, completion: nil, revision: nil)
    return unless exchange.outcome == :verified
    return if !completion && FeatureFlags.enabled?(:base_sign_in_completion_available)
    return if completion && (completion.login_attempt_id != exchange.attempt_id ||
      exchange.id_token.blank? || !exchange.refresh_credential)

    claims = exchange.claims
    return unless claims.fetch("iss") == @origin.origin

    digest = @attempt_model.handle_digest!(handle)
    actor = nil
    outcome =
      @account_model.connection_class_for_self.connected_to(role: :writing) do
        actor = @account_model.find_by(public_id: claims.fetch("sub"))
        next unless actor

        actor.with_lock do
          commit_attempt(
            exchange, digest:, session_public_id:, actor:, completion:, revision:,
          )
        end
      end

    if outcome.is_a?(Result)
      AuthenticationAuditWriter.write(@chronicle_model, @login_event, resource: actor)
      outcome
    elsif outcome == :withdrawal_frozen
      audit_refusal(actor, :withdrawal_in_progress)
      outcome
    elsif actor
      audit_refusal(actor, outcome || :session_refused)
      nil
    end
  rescue Refused, BaseSignInCompletionWriter::InvalidTransition, AcmeSelectableContext::InvalidSelection,
         RpLoginAttempt::InvalidHandle, BaseFapiVisaClient::ExchangeFailed, ActiveRecord::ActiveRecordError
    audit_refusal(actor, :session_refused) if actor
    nil
  end

  private

  def account_refusal(actor, claims)
    if actor.is_a?(Client) && ClientWithdrawalConfirmation.frozen_client?(actor)
      return :authentication_epoch_mismatch unless actor.authentication_epoch.eql?(claims["authentication_epoch"])
      return :withdrawal_in_progress if Time.at(claims.fetch("exp")).utc <= @attempt_model.database_now

      return :withdrawal_frozen
    end

    return :withdrawal_in_progress if actor.withdrawal_in_progress?
    return :account_ineligible unless actor.sign_in_allowed?

    if actor.is_a?(Client) && !actor.authentication_epoch.eql?(claims["authentication_epoch"])
      return :authentication_epoch_mismatch
    end

    nil
  end

  def audit_refusal(actor, reason)
    AuthenticationAuditWriter.write(
      @chronicle_model, @login_failed_event, resource: actor,
                                             context: { reason: reason.to_s },
    )
  end

  def commit_attempt(exchange, digest:, session_public_id:, actor:, completion:, revision:)
    @attempt_model.superclass.connected_to(role: :writing) do
      @attempt_model.transaction(requires_new: true) do
        sid = exchange.claims.fetch("sid")
        @binding_model.lock_sid!(issuer: @origin.origin, sid:)
        next if revoked_sid?(sid)
        unless completion
          next @attempt_model.with_slot(digest) do
            session = finish_locked(exchange, digest:, session_public_id:, actor:, selection: nil)
            if session.is_a?(Array)
              Result.new(session: session.first, return_path: session.last, completion: nil, review_values: {})
            else
              session
            end
          end
        end

        writer = BaseSignInCompletionWriter.new(realm: @realm)
        return_path = nil
        committed_completion = nil
        commit =
          writer.commit!(completion:, revision:) do |locked_completion, staging|
            unless locked_completion.subject_ref == actor.public_id &&
                locked_completion.login_attempt_id == exchange.attempt_id
              raise Refused
            end

            session, return_path = finish_locked(
              exchange, digest:, session_public_id:, actor:,
                        selection: staging.selection,
            )
            committed_completion = locked_completion
            session
          end
        Result.new(
          session: commit.rp_session, return_path:, completion: committed_completion,
          review_values: commit.review_values,
        )
      end
    end
  end

  def revoked_sid?(sid)
    @tombstone_model.exists?(
      issuer: @origin.origin, realm: @binding_model::REALM, client_id: @attempt_model::CLIENT_ID, sid:,
    )
  end

  def finish_locked(exchange, digest:, session_public_id:, actor:, selection:)
    claims = exchange.claims
    attempt = @attempt_model.lock.find_by!(
      id: exchange.attempt_id, client_id: @attempt_model::CLIENT_ID, issuer: @origin.origin,
      handle_digest: digest, status: "exchanging",
    )
    unless attempt.live?
      attempt.transition_locked!("expired") unless selection
      raise Refused if selection

      return :attempt_expired
    end

    raise Refused unless current_key?(attempt)
    raise Refused if session_public_id && active_session?(session_public_id)

    refusal = account_refusal(actor, claims)
    if refusal
      raise Refused if selection || !attempt.transition_locked!("failed")

      return refusal
    end

    now = @attempt_model.database_now
    id_token_expiry = Time.at(claims.fetch("exp")).utc
    visa_deadline = [id_token_expiry, now + SecurityTokenLifetimes::AUTH_ACCESS_JWT_TTL].min
    result = commit_session(claims, attempt_expires_at: attempt.expires_at, id_token_expiry:, now:)
    unless result.outcome == :committed
      return :attempt_expired if !selection && attempt.transition_locked!("expired")

      raise Refused
    end

    session = result.session
    persist_initial_selection!(session, actor, selection) if selection
    persist_session_credentials!(session, exchange, visa_deadline:)

    if attempt.is_a?(RpLoginAttempt)
      RpLoginAttemptSession.create!(rp_login_attempt: attempt, rp_session: result.session)
    end
    finished_at = @attempt_model.database_now
    raise Refused unless finished_at >= now && finished_at < session.visa_status_valid_until
    raise Refused unless attempt.transition_locked!("completed")

    [session, attempt.return_path]
  end

  def persist_initial_selection!(session, actor, selection)
    keys = %i(persona_public_id organization_public_id organization_unit_public_id)
    keys.unshift(:avatar_public_id) if @realm == :app
    result = BaseSelectorAuthority.select(surface: @realm, principal: actor, session:, params: keys.zip(selection).to_h)
    raise Refused unless result.fetch(:status) == "selected"
  end

  def persist_session_credentials!(session, exchange, visa_deadline:)
    session.visa_status_valid_until = [visa_deadline, session.absolute_expires_at].min
    session.logout_id_token_hint = exchange.id_token if exchange.id_token.present?
    session.save!
    store_refresh_credential!(session, exchange.refresh_credential)
  end

  def store_refresh_credential!(session, refresh_credential)
    return unless refresh_credential

    raise Refused if refresh_credential.expires_at <= @attempt_model.database_now

    @refresh_model.create!(
      rp_session: session, refresh_token: refresh_credential.token, refresh_expires_at: refresh_credential.expires_at,
    )
  end

  def current_key?(attempt)
    sender = @visa.sender
    sender.version == attempt.sender_key_version && sender.thumbprint == attempt.dpop_jkt
  end

  def active_session?(public_id)
    existing = @session_model.find_by(public_id:)
    existing&.active?(now: @attempt_model.database_now)
  end

  def commit_session(claims, attempt_expires_at:, id_token_expiry:, now:)
    jti_digest = Digest::SHA256.hexdigest(claims.fetch("jti"))
    RpCallbackCommitter.call(
      cell: @session_model::CELL,
      issuer: claims.fetch("iss"),
      subject: claims.fetch("sub"),
      sid: claims.fetch("sid"),
      absolute_expires_at: now + 1.hour,
      attempt_expires_at:,
      id_token_jti_digest: jti_digest,
      id_token_expires_at: id_token_expiry,
      authentication_evidence: claims.slice("acr", "amr", "auth_time").merge("id_token_jti_digest" => jti_digest),
    )
  end
end
