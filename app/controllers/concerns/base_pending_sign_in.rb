# typed: false
# frozen_string_literal: true

module BasePendingSignIn
  extend ActiveSupport::Concern

  COOKIE = "__Host-sign-in-pending"
  ATTRIBUTES = { secure: true, httponly: true, path: "/", same_site: :lax }.freeze
  REFERENCE = /\A[A-Za-z0-9_-]{43}\z/
  ACCOUNT_MODELS = { app: Client, org: Operator }.freeze

  private

  def pending_sign_in_realm = rp_realm.to_sym

  def pending_sign_in_writer
    @pending_sign_in_writer ||= BaseSignInCompletionWriter.new(realm: pending_sign_in_realm)
  end

  def pending_sign_in_visa
    @pending_sign_in_visa ||= BaseFapiVisaClient.new(origin: rp_op_origin, realm: pending_sign_in_realm)
  end

  def pending_review_values(actor)
    BaseSignInExperienceCommitter.review_differences(
      realm: pending_sign_in_realm, actor:, browser_reference: cookies["__Host-experience"],
      host: request.host.downcase,
    )
  end

  def pending_account(subject)
    model = ACCOUNT_MODELS.fetch(pending_sign_in_realm)
    model.connection_class_for_self.connected_to(role: :writing) { model.find_by(public_id: subject) }
  end

  def pending_sign_in_path(step)
    case [pending_sign_in_realm, step]
    when [:app, :review] then edit_base_app_sign_in_review_path
    when [:org, :review] then edit_base_org_sign_in_review_path
    when [:app, :selection] then edit_base_app_sign_in_selection_path
    when [:org, :selection] then edit_base_org_sign_in_selection_path
    when [:app, :save_review] then base_app_sign_in_review_path
    when [:org, :save_review] then base_org_sign_in_review_path
    when [:app, :save_selection] then base_app_sign_in_selection_path
    when [:org, :save_selection] then base_org_sign_in_selection_path
    when [:app, :completion] then base_app_sign_in_completion_path
    when [:org, :completion] then base_org_sign_in_completion_path
    when [:app, :bootstrap] then base_app_sign_in_bootstrap_path
    when [:org, :bootstrap] then base_org_sign_in_bootstrap_path
    else raise ArgumentError, "Unknown pending sign-in path"
    end
  end

  def clear_pending_sign_in_cookie
    cookies.delete(COOKIE, **ATTRIBUTES)
  end

  def protect_pending_sign_in_response
    response.set_header("Cache-Control", "private, no-store")
    response.set_header("Referrer-Policy", "no-referrer")
  end
end
