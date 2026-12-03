# typed: false
# frozen_string_literal: true

module Base
  module Org
    module Support
      module Clients
        # adr/operator-capability-authorization.md, Support: forced revocation of an app-realm
        # Client's sessions. It ends the sessions that exist when the revocation reads them; it is
        # not an access lock, so the Client may sign in again afterwards.
        #
        # Order: authenticate, load the target, authorize the capability, then Step-Up. An operator
        # without the capability is refused before any Step-Up ceremony can start.
        class RevocationsController < Base::Org::ApplicationController
          include ::SurfaceInertiaPage
          include ::OrgAdministrationPage
          include ::OrgAdministrativeAudit
          include ::OrgSupportSessionRevocationPage

          AUTHENTICATION_MODE = :private
          REALM = "app"
          STEP_UP_SCOPE = "support_session_revoke"

          layout "base/org/inertia"
          inertia_share chrome: -> { surface_chrome }
          inertia_share clear_history: -> { session[:inertia_clear_history] == true }

          declare_authentication_mode! :private

          before_action :no_store

          public

          def show
            target = find_target!
            authorize!(target, to: :show?, with: SupportClientPolicy)
            render inertia: "base/org/support/revocations/show",
                   props: revocation_result_props(
                     chronicle: recorded_revocation!(target), target:, realm: REALM, up_link: account_link,
                   )
          end

          def new
            target = find_target!
            authorize!(target, to: :revoke_sessions?, with: SupportClientPolicy)
            return if require_step_up!(scope: STEP_UP_SCOPE) == false

            render_confirmation(target)
          end

          def create
            target = find_target!
            authorize!(target, to: :revoke_sessions?, with: SupportClientPolicy)
            return if require_step_up!(scope: STEP_UP_SCOPE) == false

            reason_code, ticket_id, operation_id = revocation_input!
            chronicle = commit_revocation(target, reason_code:, ticket_id:, operation_id:)
            return head :service_unavailable unless chronicle

            redirect_to(
              base_org_support_client_revocation_path(target.public_id, chronicle.event_uuid),
              status: :see_other,
            )
          rescue InvalidRevocationInput => e
            render_confirmation(target, errors: e.errors, status: :unprocessable_content)
          rescue OrgAdministrativeAudit::OperationConflictError
            head :conflict
          rescue OrgAdministrativeAudit::IntentUnavailableError
            head :service_unavailable
          rescue OrgSupportRpSessionRevocation::Denied
            head :forbidden
          end

          private

          def account_ref = params.expect(:client_id)

          def find_target! = Client.find_by!(public_id: account_ref)

          def account_link = { label: account_ref, href: base_org_support_client_path(account_ref) }

          def no_store
            response.headers["Cache-Control"] = "private, no-store"
          end

          def commit_revocation(target, reason_code:, ticket_id:, operation_id:)
            evidence = current_step_up_evidence
            token = browser_rp_access_state.rp_session
            audited_administrative_operation(
              operation_id:, action: AUDIT_ACTION, subject: target, reason_code:,
              metadata: revocation_audit_metadata(target:, realm: REALM, ticket_id:),
              changeset: { before: { active_session_count: OrgSupportRpSessionRevocation.active_count(target:) } },
            ) do
              count = OrgSupportRpSessionRevocation.call(actor: current_operator, target:, token:, evidence:)
              { revoked_count: count }
            end
          end

          def render_confirmation(target, errors: {}, status: :ok)
            view_target = Struct.new(:public_id, :access_state, :active_session_count)
              .new(target.public_id, target.access_state, OrgSupportRpSessionRevocation.active_count(target:))
            props = revocation_confirmation_props(
              target: view_target, realm: REALM, errors:, values: submitted_values,
              action_path: base_org_support_client_revocations_path(account_ref), up_link: account_link,
            )
            render inertia: "base/org/support/revocations/new", props:, status:
          end

          def submitted_values
            { reason_code: params[:reason_code].to_s, ticket_id: params[:ticket_id].to_s }
          end
        end
      end
    end
  end
end
