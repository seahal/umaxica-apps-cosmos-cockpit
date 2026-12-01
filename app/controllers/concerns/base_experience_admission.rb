# typed: false
# frozen_string_literal: true

module BaseExperienceAdmission
  extend ActiveSupport::Concern
  include ::ProblemDetailsRendering

  public

  def resolve_param_context
    case self.class::EXPERIENCE_ADMISSION
    when :guest then require_guest_experience
    when :identity then require_identity_experience
    end
    super unless performed?
  end

  private

  def authorize_account_experience
    rule =
      case request.request_method
      when "GET", "HEAD" then :show?
      when "DELETE" then :destroy?
      else :update?
      end
    authorize!(current_resource, to: rule, with: AccountExperiencePolicy)
  end

  def require_guest_experience
    signed_in = experience_signed_in?
    return if performed? || !signed_in

    if request.format.json? || controller_path.include?("/api/")
      render_problem(:authorization_denied)
    else
      render plain: t("base.experience_cutover.signed_out_required"), status: :forbidden
    end
  end

  def require_identity_experience
    signed_in = experience_signed_in?
    return if performed? || signed_in

    if request.format.json? || controller_path.include?("/api/")
      render_problem(:authentication_required)
    else
      render plain: t("base.experience_cutover.signed_in_required"), status: :unauthorized
    end
  end
end
