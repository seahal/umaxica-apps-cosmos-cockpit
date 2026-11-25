# frozen_string_literal: true

# Refreshes only on demand after the previously granted Base deadline. The network request
# holds the per-session lease, but no database row lock.
class BaseRpSessionRefreshOperation
  REFRESH_MODELS = {
    RpBaseAppSession => RpBaseAppSessionRefreshToken,
    RpBaseOrgSession => RpBaseOrgSessionRefreshToken,
  }.freeze

  def initialize(session:, binding:, visa:)
    @session = session
    @binding = binding
    @visa = visa
    @record_class = session.class.connection_class_for_self
    @refresh_model = REFRESH_MODELS.fetch(session.class)
  end

  def self.call(...) = new(...).call
  public_class_method :call

  public

  def call
    unless record_class.database_writer_available?
      raise BaseFapiVisaClient::ExchangeFailed, "Base session writer is unavailable"
    end

    now = record_class.database_now
    return true if deadline_live?(now)

    BaseVisaStatusLeaseAdapter.new.synchronize(cell: binding.client_id, session_id: session.public_id, retain: true) do
      refresh_if_due
    end
  rescue BaseVisaStatusLeaseAdapter::Unavailable, BaseFapiVisaClient::ExchangeFailed => e
    # A missing writer cannot attest to either the deadline or concurrent revocation.
    raise e unless record_class.database_writer_available?

    session.reload
    deadline_live?(record_class.database_now)
  end

  private

  attr_reader :session, :binding, :visa, :record_class, :refresh_model

  def deadline_live?(now)
    session.visa_status_valid_until > now && current_session?(now)
  end

  def current_session?(now)
    session.op_session_binding_id == binding.id && session.active?(now:)
  end

  def refresh_if_due
    session.reload
    started_at = record_class.database_now
    return true if deadline_live?(started_at)
    return false unless current_session?(started_at)

    credential = refresh_model.find_by(rp_session_id: session.id)
    return false unless credential && credential.refresh_expires_at > started_at

    result = visa.refresh(refresh_token: credential.refresh_token, started_at:)
    commit_refresh(result, credential, started_at:)
  end

  def commit_refresh(result, credential, started_at:)
    record_class.transaction do
      binding.class.lock_sid!(issuer: binding.issuer, sid: binding.sid)
      binding.lock!
      session.lock!
      now = record_class.database_now
      next false if now < started_at || !current_session?(now)

      current = refresh_model.lock.find_by(rp_session_id: session.id)
      next false unless current && current.id == credential.id && current.refresh_token == credential.refresh_token

      if result.outcome == :invalid_grant
        RpCellSessionRevoker.record_inactive!(binding)
        next false
      end

      apply_renewal(result, current, started_at:, now:)
    end
  end

  def apply_renewal(result, current, started_at:, now:)
    return false unless result.outcome == :renewed

    replacement = result.refresh_credential
    refresh_expires_at = current.refresh_expires_at
    refresh_expires_at = [refresh_expires_at, replacement.expires_at].min if replacement
    deadline = [session.absolute_expires_at, refresh_expires_at, started_at + result.access_lifetime.seconds].min
    return false unless deadline > now

    if replacement && (replacement.token != current.refresh_token || refresh_expires_at < current.refresh_expires_at)
      current.update!(refresh_token: replacement.token, refresh_expires_at:)
    end
    session.update!(visa_status_valid_until: deadline)
    true
  end
end
