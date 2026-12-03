# typed: false
# frozen_string_literal: true

module Base
  module Org
    module Iam
      # adr/operator-capability-authorization.md, IAM: capability grants. Granting needs
      # iam.capability.grant, the granted capability itself (delegation never widens), a target
      # other than the granter, and Step-Up. IAM capabilities are not grantable here at all.
      class GrantsController < Base::Org::ApplicationController
        include ::SurfaceInertiaPage
        include ::OrgAdministrationPage

        AUTHENTICATION_MODE = :private
        AUDIT_ACTION = "iam.capability.granted"
        STEP_UP_SCOPE = "operator_capability"
        DURATIONS = { "7" => 7.days, "30" => 30.days, "90" => 90.days, "180" => 180.days }.freeze
        TICKET_ID_FORMAT = OperatorCapabilityGrant::TICKET_ID_FORMAT
        declare_authentication_mode! :private

        GRANT_STATE_KEYS = {
          "revoked" => "base.org.admin.grants.states.revoked",
          "in_force" => "base.org.admin.grants.states.in_force",
          "pending" => "base.org.admin.grants.states.pending",
          "expired" => "base.org.admin.grants.states.expired",
        }.freeze

        layout "base/org/inertia"
        inertia_share chrome: -> { surface_chrome }
        inertia_share clear_history: -> { session[:inertia_clear_history] == true }

        before_action :no_store

        public

        # R5-WU12: grants are read, issued and revoked by the IAM owner over HTTPS.
        def index
          authorize!(OperatorCapabilityGrant, to: :index?, with: OperatorCapabilityGrantPolicy)
          query = admin_query
          relation = OperatorCapabilityGrant.includes(:operator).order(created_at: :desc, id: :desc)
          relation = relation.joins(:operator).where(operators: { public_id: query }) if query
          grants, page, more = admin_paginate(relation)
          data = {
            "grants" => grants.map { |grant| grant_json(grant) },
            "page" => page,
            "next_page" => (page + 1 if more),
            "can_grant" => allowed_to?(:grant_screen?, OperatorCapabilityGrant, with: OperatorCapabilityGrantPolicy),
          }
          render inertia: "base/org/iam/grants/index",
                 props: {
                   title: t("base.org.admin.grants.title"),
                   up_link: { label: t("base.org.admin.iam.title"), href: base_org_iam_index_path },
                   context: admin_context(realm: nil),
                   columns: [t("base.org.admin.fields.grant_id"), t("base.org.admin.fields.operator"),
                             t("base.org.admin.fields.capability"), t("base.org.admin.fields.state"),
                             t("base.org.admin.fields.expires_at"),],
                   rows: data.fetch("grants").map { |grant| grant_row(grant) },
                   empty_message: t("base.org.admin.grants.empty"),
                   search: {
                     action: base_org_iam_grants_path,
                     label: t("base.org.admin.search.operator_public_id"),
                     name: "q",
                     value: query.to_s,
                     submit_label: t("base.org.admin.search.submit"),
                     maxlength: OrgAdministrationPage::MAX_QUERY_LENGTH,
                   },
                   pagination: admin_pagination_links(
                     page: data.fetch("page"), more: data["next_page"].present?,
                     path_builder: ->(number) { base_org_iam_grants_path(q: query, page: number) },
                   ),
                   actions: data.fetch("can_grant") ? [{ label: t("base.org.admin.grants.new_action"),
                                                         href: new_base_org_iam_grant_path, }] : [],
                 }
        end

        def show
          record = OperatorCapabilityGrant.includes(:operator, :granted_by_operator, :revoked_by_operator)
            .find_by!(public_id: params.expect(:id))
          authorize!(record, to: :show?, with: OperatorCapabilityGrantPolicy)
          grant = grant_json(record, detail: true)
          render inertia: "base/org/iam/grants/show",
                 props: {
                   title: t("base.org.admin.grants.show_title", public_id: grant.fetch("public_id")),
                   up_link: { label: t("base.org.admin.grants.title"), href: base_org_iam_grants_path },
                   context: admin_context(realm: nil),
                   fields: grant_fields(grant),
                   actions: revoke_actions(grant, allowed_to?(:revoke?, record, with: OperatorCapabilityGrantPolicy)),
                   sections: [],
                 }
        end

        def new
          authorize!(OperatorCapabilityGrant, to: :grant_screen?, with: OperatorCapabilityGrantPolicy)
          return if require_step_up!(scope: STEP_UP_SCOPE) == false

          render_confirmation
        end

        def create
          authorize!(OperatorCapabilityGrant, to: :grant_screen?, with: OperatorCapabilityGrantPolicy)
          return if require_step_up!(scope: STEP_UP_SCOPE) == false

          input = grant_input
          if input.key?(:invalid)
            return render_confirmation(errors: input.except(:invalid), status: :unprocessable_content)
          end

          subject = input.delete(:operator)
          grant = OperatorCapabilityGrant.new(operator: subject, capability: input.fetch(:capability))
          authorize!(grant, to: :create?, with: OperatorCapabilityGrantPolicy)
          result = OrgIamOwnerMutationOperation.grant(
            **input, actor: current_operator, subject:, token: browser_rp_access_state.rp_session,
                     evidence: current_step_up_evidence, request:,
          )
          return head :forbidden if result.status == :denied
          return head :service_unavailable unless result.status == :confirmed

          redirect_to(granted_path(result.outcome.result.fetch("grant_public_id")), status: :see_other)
        rescue OrgIamAuditedCommitter::OperationConflict
          render_confirmation(errors: { operation_id: t("base.org.admin.errors.conflict") }, status: :conflict)
        rescue OrgAdministrativeAudit::IntentUnavailableError
          head :service_unavailable
        end

        private

        def render_confirmation(errors: {}, status: :ok)
          screen = {
            "grantable_capabilities" => grantable_capabilities,
            "reason_codes" => OperatorCapabilityGrant::DELEGATED_GRANT_REASON_CODES,
            "durations" => DURATIONS.keys,
          }
          render inertia: "base/org/iam/grants/new", props: confirmation_props(screen, errors:), status:
        end

        def grantable_capabilities
          now = Time.current
          operator = current_operator
          return [] unless operator.persisted? && operator.capability_eligible?(now)

          eligible = OperatorCapabilityGrant::CAPABILITIES - OperatorCapabilityGrant::BOOTSTRAP_ONLY_CAPABILITIES
          held = operator.capability_grants.in_force(now).where(capability: eligible).distinct.pluck(:capability)
          eligible & held
        end

        def grant_input
          errors = {}
          public_id = params[:operator_public_id]
          operator = Operator.find_by(public_id:) if public_id.is_a?(String) && Operator::PUBLIC_ID_FORMAT.match?(public_id)
          if operator.nil? || !operator.capability_eligible?
            errors[:operator_public_id] = t("base.org.admin.errors.operator")
          elsif operator.id == current_operator.id
            errors[:operator_public_id] = t("base.org.admin.errors.self_grant")
          end
          capability = listed(
            :capability, OperatorCapabilityGrant::CAPABILITIES, errors,
            "base.org.admin.errors.capability",
          )
          reason_code = listed(
            :reason_code, OperatorCapabilityGrant::DELEGATED_GRANT_REASON_CODES, errors,
            "base.org.admin.errors.reason_code",
          )
          duration_key = listed(:duration_days, DURATIONS.keys, errors, "base.org.admin.errors.duration")
          ticket_id = params[:ticket_id]
          ticket_id = nil if ticket_id == ""
          if ticket_id && !(ticket_id.is_a?(String) && OperatorCapabilityGrant::TICKET_ID_FORMAT.match?(ticket_id))
            errors[:ticket_id] = t("base.org.admin.errors.ticket_id")
          end
          operation_id = params[:operation_id]
          unless operation_id.is_a?(String) && OrgAdministrativeAudit::OPERATION_ID_FORMAT.match?(operation_id)
            errors[:operation_id] = t("base.org.admin.errors.operation_id")
          end
          return errors.merge(invalid: true) if errors.any?

          { operator:,
            capability:,
            reason_code:,
            duration_days: Integer(duration_key, 10),
            ticket_id:,
            operation_id:, }
        end

        def listed(key, allowed, errors, message_key)
          value = params[key]
          return value if value.is_a?(String) && allowed.include?(value)

          errors[key] = t(message_key)
          nil
        end

        def grant_json(grant, detail: false)
          row = {
            public_id: grant.public_id,
            operator_public_id: grant.operator.public_id,
            capability: grant.capability,
            state: grant_record_state(grant),
            expires_at: grant.expires_at&.iso8601,
          }
          return row.stringify_keys unless detail

          row.merge(
            origin: grant.origin, granted_by_public_id: grant.granted_by_operator&.public_id,
            reason_code: grant.reason_code, ticket_id: grant.ticket_id, starts_at: grant.starts_at&.iso8601,
            revoked_at: grant.revoked_at&.iso8601, revoked_by_public_id: grant.revoked_by_operator&.public_id,
          ).stringify_keys
        end

        def grant_record_state(grant)
          if grant.revoked? then "revoked"
          elsif grant.in_force? then "in_force"
          elsif grant.starts_at > Time.current then "pending"
          else "expired"
          end
        end

        def no_store
          response.headers["Cache-Control"] = "private, no-store"
        end

        def granted_path(grant_public_id)
          return base_org_iam_grant_path(grant_public_id) if grant_public_id.present?

          # The audit row could not record the result; the grant list is the place to verify it.
          base_org_iam_grants_path(q: params[:operator_public_id])
        end

        def grant_state(state)
          t(GRANT_STATE_KEYS.fetch(state))
        end

        def revoke_actions(grant, can_revoke)
          return [] unless can_revoke

          [{ label: t("base.org.admin.grants.revoke_action"),
             href: new_base_org_iam_grant_revocation_path(grant.fetch("public_id")), }]
        end

        def owner_time(value)
          admin_time(value && Time.zone.parse(value))
        end

        def grant_row(grant)
          {
            key: grant.fetch("public_id"),
            cells: [grant.fetch("public_id"), grant.fetch("operator_public_id"), grant.fetch("capability"),
                    grant_state(grant.fetch("state")), owner_time(grant["expires_at"]),],
            href: base_org_iam_grant_path(grant.fetch("public_id")),
          }
        end

        def grant_fields(grant)
          [
            { term: t("base.org.admin.fields.grant_id"), description: grant.fetch("public_id") },
            { term: t("base.org.admin.fields.operator"), description: grant.fetch("operator_public_id") },
            { term: t("base.org.admin.fields.capability"), description: grant.fetch("capability") },
            { term: t("base.org.admin.fields.state"), description: grant_state(grant.fetch("state")) },
            { term: t("base.org.admin.fields.origin"), description: grant["origin"] },
            { term: t("base.org.admin.fields.granted_by"),
              description: grant["granted_by_public_id"] || t("base.org.admin.values.bootstrap"), },
            { term: t("base.org.admin.fields.reason_code"), description: grant["reason_code"] },
            { term: t("base.org.admin.fields.ticket_id"),
              description: grant["ticket_id"] || t("base.org.admin.values.none"), },
            { term: t("base.org.admin.fields.starts_at"), description: owner_time(grant["starts_at"]) },
            { term: t("base.org.admin.fields.expires_at"), description: owner_time(grant["expires_at"]) },
            { term: t("base.org.admin.fields.revoked_at"), description: owner_time(grant["revoked_at"]) },
            { term: t("base.org.admin.fields.revoked_by"),
              description: grant["revoked_by_public_id"] || t("base.org.admin.values.none"), },
          ]
        end

        def confirmation_props(screen, errors: {})
          {
            title: t("base.org.admin.grants.new_title"),
            up_link: { label: t("base.org.admin.grants.title"), href: base_org_iam_grants_path },
            context: admin_context(realm: nil),
            target: [],
            effect: t("base.org.admin.grants.effect"),
            action: base_org_iam_grants_path,
            fields: grant_form_fields(screen),
            acknowledgement: t("base.org.admin.grants.acknowledgement"),
            submit_label: t("base.org.admin.grants.submit"),
            errors: errors,
          }
        end

        def grant_form_fields(screen)
          [
            { kind: "text",
              name: "operator_public_id",
              label: t("base.org.admin.fields.operator"),
              value: params[:operator_public_id].to_s,
              maxlength: Operator::PUBLIC_ID_LENGTH,
              required: true, },
            { kind: "select",
              name: "capability",
              label: t("base.org.admin.fields.capability"),
              value: "",
              options: Array(screen["grantable_capabilities"]).map { |capability|
                { value: capability, label: capability }
              }, },
            { kind: "select",
              name: "reason_code",
              label: t("base.org.admin.fields.reason_code"),
              value: "",
              options: Array(screen["reason_codes"]).map { |code| { value: code, label: code } }, },
            { kind: "select",
              name: "duration_days",
              label: t("base.org.admin.fields.duration_days"),
              value: "30",
              options: Array(screen["durations"]).map { |days| { value: days, label: days } }, },
            { kind: "text",
              name: "ticket_id",
              label: t("base.org.admin.fields.ticket_id"),
              value: "",
              maxlength: 64,
              required: false, },
            { kind: "hidden", name: "operation_id", value: admin_operation_id },
          ]
        end
      end
    end
  end
end
