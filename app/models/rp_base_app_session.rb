# typed: false
# frozen_string_literal: true

class RpBaseAppSession < RpBaseAppRecord
  self.table_name = "rp_sessions"

  CELL = RpCellBinding.fetch("rp_base_app")
  REALM = CELL.realm
  CLIENT_ID = CELL.client_id
  SIGN_OUT_REFERENCE_PURPOSE = :base_app_session_sign_out

  include PublicId
  include RpBaseSessionSignOut

  before_validation :generate_public_id, on: :create
  before_validation :refresh_generated_public_id_after_collision, on: :create
  before_create :generate_public_id
  around_create :retry_public_id_collision
  validate :public_id_immutable_after_create, on: :update
  validates :public_id, presence: true, length: { is: PublicId::GENERATION_SIZE }, uniqueness: true
  encrypts :logout_id_token_hint

  belongs_to :op_session_binding, class_name: "RpBaseAppOpSessionBinding", inverse_of: :sessions
  has_one :authentication_evidence,
          class_name: "RpBaseAppSessionAuthenticationEvidence",
          foreign_key: :rp_session_id,
          inverse_of: :rp_session,
          dependent: :destroy
  has_many :step_up_states,
           class_name: "RpStepUpState",
           foreign_key: :rp_session_id,
           inverse_of: :rp_session,
           dependent: :restrict_with_error
  has_one :actor_selection,
          class_name: "RpBaseAppSessionSelection",
          foreign_key: :rp_session_id,
          inverse_of: :rp_session,
          dependent: :destroy
  has_one :rp_login_attempt_session,
          class_name: "RpLoginAttemptSession",
          foreign_key: :rp_session_id,
          inverse_of: :rp_session,
          dependent: :restrict_with_error

  # The partial index counts every unrevoked row, including an expired one.
  validates :op_session_binding_id,
            uniqueness: { conditions: -> { where(revoked_at: nil) } },
            on: :create, if: -> { revoked_at.nil? }

  validates :absolute_expires_at, presence: true
  validates :installed_generation, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :identity_binding_must_be_resolved
  validates :current_access_jti_digest, length: { maximum: 64 }

  scope :active_for_identity, ->(identity_id, now:) {
    joins(:op_session_binding)
      .where(revoked_at: nil, rp_op_session_bindings: { revoked_at: nil, identity_binding_id: identity_id })
      .where("rp_sessions.absolute_expires_at > ?", now)
  }

  public

  def active?(now: Time.current)
    return false if revoked_at.present? || op_session_binding_id.blank? || absolute_expires_at.blank? ||
      absolute_expires_at <= now

    RpBaseAppRecord.connected_to(role: :writing) do
      RpBaseAppOpSessionBinding.exists?(id: op_session_binding_id, revoked_at: nil)
    end
  end

  def selected_actor_context?
    RpBaseAppRecord.connected_to(role: :writing) do
      RpBaseAppSessionSelection.exists?(rp_session_id: id)
    end
  end

  def first_method_bootstrap_allowed?(actor:)
    evidence = RpBaseAppSessionAuthenticationEvidence.find_by(rp_session_id: id)
    evidence && evidence.authentication_context == AuthenticationContextValue::NORMAL_KEY &&
      evidence.amr.present? && evidence.amr.exclude?("secret") &&
      !actor.access_token_stale_for_administrative_lock?("iat" => evidence.auth_time)
  end

  # An issuance is immutable and bound to its issuing browser session. Carry that binding
  # forward only when each replacement was issued while verifying this exact issuance.
  def continues_secret_issuance?(issuance_ref:, browser_session_ref:)
    return true if public_id == browser_session_ref

    paths = ["/secret_issuances/#{issuance_ref}", "/secret_issuances/#{issuance_ref}/presentation"]
    current_id = id
    loop do
      state_id = RpBaseAppSessionStepUpEvidence.where(rp_session_id: current_id).pick(:rp_step_up_state_id)
      previous_id = RpStepUpState.where(
        id: state_id, state_id: RpStepUpStateStatus::INSTALLED, return_target: paths,
      ).pick(:rp_session_id)
      return false unless previous_id && previous_id < current_id

      previous = RpBaseAppSession.where(id: previous_id, op_session_binding_id:).where.not(revoked_at: nil)
        .pick(:public_id)
      return false unless previous
      return true if previous == browser_session_ref

      current_id = previous_id
    end
  end

  private

  def identity_binding_must_be_resolved
    return if op_session_binding&.identity_binding_id.present?

    errors.add(:op_session_binding, "must have a resolved identity binding")
  end
end
