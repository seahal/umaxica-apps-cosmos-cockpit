# typed: false
# frozen_string_literal: true

module Base
  module Org
    module Iam
      module Grants
        # adr/operator-capability-authorization.md, IAM: revoking one capability grant. The model
        # refuses to revoke the last in-force holder of a continuity capability.
        class RevocationsController < Base::Org::ApplicationController
          include ::SurfaceInertiaPage
          include ::OrgAdministrationPage

          AUTHENTICATION_MODE = :private
          AUDIT_ACTION = "iam.capability.revoked"
          STEP_UP_SCOPE = "operator_capability"

          layout "base/org/inertia"
          inertia_share chrome: -> { surface_chrome }
          inertia_share clear_history: -> { session[:inertia_clear_history] == true }

          declare_authentication_mode! :private

          before_action :no_store

          public

          def new
            grant = find_grant!
            authorize!(grant, to: :revoke?, with: OperatorCapabilityGrantPolicy)

            render_confirmation(grant)
          end

          def create
            grant = find_grant!
            authorize!(grant, to: :submit_revocation?, with: OperatorCapabilityGrantPolicy)
            return if require_step_up!(scope: STEP_UP_SCOPE) == false

            reason_code = params[:reason_code]
            operation_id = params[:operation_id]
            errors = revoke_errors(reason_code, operation_id)
            return render_confirmation(grant, errors:, status: :unprocessable_content) if errors.any?

            result = OrgIamOwnerMutationOperation.revoke(
              actor: current_operator, token: browser_rp_access_state.rp_session, evidence: current_step_up_evidence,
              operation_id:, grant:, reason_code:, request:,
            )
            return head :forbidden if result.status == :denied
            return head :service_unavailable unless result.status == :confirmed

            redirect_to(base_org_iam_grant_path(grant.public_id), status: :see_other)
          rescue OrgIamAuditedCommitter::LastHolderRejected
            render_confirmation(
              grant, errors: { base: t("base.org.admin.errors.last_holder") },
                     status: :unprocessable_content,
            )
          rescue OrgIamAuditedCommitter::OperationConflict
            render_confirmation(grant, errors: { base: t("base.org.admin.errors.conflict") }, status: :conflict)
          rescue OrgAdministrativeAudit::IntentUnavailableError
            head :service_unavailable
          end

          private

          def find_grant!
            OperatorCapabilityGrant.includes(:operator).find_by!(public_id: params.expect(:grant_id))
          end

          def revoke_errors(reason_code, operation_id)
            errors = {}
            unless reason_code.is_a?(String) && OperatorCapabilityGrant::REVOKE_REASON_CODES.include?(reason_code)
              errors[:reason_code] = t("base.org.admin.errors.reason_code")
            end
            unless operation_id.is_a?(String) && OrgAdministrativeAudit::OPERATION_ID_FORMAT.match?(operation_id)
              errors[:operation_id] = t("base.org.admin.errors.operation_id")
            end
            errors
          end

          def render_confirmation(grant, errors: {}, status: :ok)
            data = {
              "public_id" => grant.public_id,
              "operator_public_id" => grant.operator.public_id,
              "capability" => grant.capability,
              "expires_at" => grant.expires_at&.iso8601,
            }
            render inertia: "base/org/iam/grants/revocations/new", props: confirmation_props(data, errors:), status:
          end

          def no_store
            response.headers["Cache-Control"] = "private, no-store"
          end

          def confirmation_props(grant, errors: {})
            {
              title: t("base.org.admin.grants.revoke_title"),
              up_link: { label: grant.fetch("public_id"), href: base_org_iam_grant_path(grant.fetch("public_id")) },
              context: admin_context(realm: nil),
              target: [
                { term: t("base.org.admin.fields.grant_id"), description: grant.fetch("public_id") },
                { term: t("base.org.admin.fields.operator"), description: grant["operator_public_id"] },
                { term: t("base.org.admin.fields.capability"), description: grant["capability"] },
                { term: t("base.org.admin.fields.expires_at"),
                  description: admin_time(grant["expires_at"] && Time.zone.parse(grant["expires_at"])), },
              ],
              effect: t("base.org.admin.grants.revoke_effect"),
              action: base_org_iam_grant_revocation_path(grant.fetch("public_id")),
              fields: [
                { kind: "select",
                  name: "reason_code",
                  label: t("base.org.admin.fields.reason_code"),
                  value: "",
                  options: OperatorCapabilityGrant::REVOKE_REASON_CODES.map { |code| { value: code, label: code } }, },
                { kind: "hidden", name: "operation_id", value: admin_operation_id },
              ],
              acknowledgement: t("base.org.admin.grants.revoke_acknowledgement"),
              submit_label: t("base.org.admin.grants.revoke_submit"),
              errors: errors,
            }
          end
        end
      end
    end
  end
end
