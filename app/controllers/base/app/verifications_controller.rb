# typed: false
# frozen_string_literal: true

module Base
  module App
    class VerificationsController < Base::App::ApplicationController
      include BaseStepUpIntent
      include SurfaceInertiaPage

      AUTHENTICATION_MODE = :private

      layout "base/app/inertia"
      inertia_share chrome: -> { surface_chrome }
      inertia_share clear_history: -> { session[:inertia_clear_history] == true }

      declare_authentication_mode! :private

      public

      def show
        authorize!(current_client, to: :show?)
        response.set_header("Cache-Control", "private, no-store")
        return if reject_step_up_for_authentication_context!

        return_target, intent = verification_request
        if reuse_evidence?(return_target) && intent.nil?
          return redirect_to(return_target, status: :see_other, allow_other_host: false)
        end

        purpose = step_up_purpose(return_target)
        return render_no_step_up_methods(purpose) unless step_up_method_available?

        render inertia: true, props: {
          **purpose,
          unavailable: nil,
          form: {
            action: base_app_verification_path(ri: params[:ri]),
            scope: params[:scope].to_s,
            pt: params[:pt].to_s,
            return_target: return_target,
            submit_label: t("actions.continue"),
          },
          cancel: verification_cancel_link,
        }
      rescue ActionController::BadRequest
        render plain: I18n.t("errors.messages.invalid_request"), status: :bad_request
      rescue ActiveRecord::ActiveRecordError
        head :service_unavailable
      end

      def create
        authorize!(current_client, to: :show?)
        response.set_header("Cache-Control", "private, no-store")
        return if reject_step_up_for_authentication_context!

        return_target, intent = verification_request
        return return_to_verified_page(return_target) if intent.nil? && reuse_evidence?(return_target)

        raise AccessOpDataUnavailableError unless step_up_method_available?

        started = start_rp_step_up(return_target, intent)
        log_step_up_ceremony(
          "admission_issued", ceremony_ref: StepUpObservabilityDigest.ceremony_ref(started.state_ref),
                              outcome: "issued", state_after: "pending", purpose: "step_up",
        )
        redirect_to_surface_url(started.authorization_url, status: :see_other)
      rescue ActionController::BadRequest, URI::InvalidURIError => e
        log_step_up_ceremony(
          "refused",
          outcome: "refused",
          reason_code: "malformed_request",
          error_class: e.class.name,
          stage: "rp_start",
        )
        render plain: I18n.t("errors.messages.invalid_request"), status: :bad_request
      rescue RpStepUpStartIssuer::Refused => e
        log_step_up_ceremony(
          "refused",
          outcome: "refused",
          reason_code: e.reason_code,
          error_class: e.class.name,
          stage: "rp_start",
        )
        render plain: t("sign.app.verification.step_up_refused"), status: :conflict
      rescue AccessOpDataUnavailableError, BaseFapiVisaClient::ExchangeFailed,
             ::Oidc::AcmeServiceOrigin::ConfigurationUnavailable
        render plain: t("oidc_rp.retry_later"), status: :service_unavailable
      rescue ActiveRecord::ActiveRecordError => e
        log_step_up_ceremony(
          "refused",
          outcome: "unavailable",
          reason_code: "persistence_unavailable",
          error_class: e.class.name,
          stage: "rp_start",
        )
        render plain: t("oidc_rp.retry_later"), status: :service_unavailable
      end

      private

      def render_no_step_up_methods(purpose)
        registrations = []
        session = browser_rp_access_state.rp_session
        if StepUpBootstrapEligibilityQuery.for_app_session?(actor: current_client, session:)
          registrations << {
            href: new_base_app_identity_passkey_enrollment_path(ri: params[:ri]),
            label: t("base.shared.identity.passkeys.enrollment_title"),
          }
          if current_client.security_mode_id == SecurityModeConfigurable::NORMAL
            registrations << {
              href: new_base_app_identity_email_enrollment_path(ri: params[:ri]),
              label: t("auth.step_up.register_first_email"),
            }
            registrations << {
              href: new_base_app_identity_totp_enrollment_path(ri: params[:ri]),
              label: t("auth.step_up.register_first_totp"),
            }
          end
        end
        message =
          if registrations.empty?
            unavailable_step_up_message(current_client)
          else
            t("auth.step_up.no_available_methods")
          end
        render inertia: true, props: {
          **purpose,
          unavailable: {
            message:,
            registrations:,
          },
          form: nil,
          cancel: verification_cancel_link,
        }
      end

      def step_up_purpose(return_target)
        scoped_copy = step_up_scope_purpose(params[:scope], return_target)
        return scoped_copy if scoped_copy

        case return_target
        when URI.parse(base_app_identity_birthdate_path).path
          { title: t("sign.app.verification.purpose.birthdate.title"),
            description: t("sign.app.verification.purpose.birthdate.description"), }
        when %r{\A/identity/emails/[A-Za-z0-9_-]{21}/edit\z}
          { title: t("sign.app.verification.purpose.email.title"),
            description: t("sign.app.verification.purpose.email.description"), }
        when StepUpScopeCatalog::APP_MFA_CHALLENGE_PATH
          { title: t("sign.app.verification.purpose.mfa.title"),
            description: t("sign.app.verification.purpose.mfa.description"), }
        when URI.parse(new_base_app_identity_passkey_enrollment_path).path
          { title: t("sign.app.verification.purpose.passkey_enrollment.title"),
            description: t("sign.app.verification.purpose.passkey_enrollment.description"), }
        when %r{\A/identity/passkeys/[A-Za-z0-9_-]{21}(?:/edit)?\z}
          { title: t("sign.app.verification.purpose.passkey_management.title"),
            description: t("sign.app.verification.purpose.passkey_management.description"), }
        when %r{\A/secret_issuances/[A-Za-z0-9_-]{21}(?:/reattempt|/presentation)?\z}
          { title: t("sign.app.verification.purpose.secret_issuance.title"),
            description: t("sign.app.verification.purpose.secret_issuance.description"), }
        when URI.parse(new_base_app_secret_path).path, %r{\A/identity/secrets/[A-Za-z0-9_-]{21}(?:/edit)?\z}
          { title: t("sign.app.verification.purpose.secret_management.title"),
            description: t("sign.app.verification.purpose.secret_management.description"), }
        when URI.parse(base_app_identity_sessions_path).path, URI.parse(base_app_sessions_path).path
          { title: t("sign.app.verification.purpose.sessions.title"),
            description: t("sign.app.verification.purpose.sessions.description"), }
        when %r{\A/identity/social/(google|apple)(/edit)?\z}
          match = Regexp.last_match
          social_step_up_purpose(match[1], unlink_confirmation: match[2].present?)
        when %r{\A/identity/totps/[A-Za-z0-9_-]{21}(?:/edit)?\z}
          { title: t("sign.app.verification.purpose.totp.title"),
            description: t("sign.app.verification.purpose.totp.description"), }
        when URI.parse(new_base_app_identity_withdrawal_path).path
          { title: t("sign.app.verification.purpose.withdrawal.title"),
            description: t("sign.app.verification.purpose.withdrawal.description"), }
        else
          { title: t("sign.app.verification.purpose.generic.title"),
            description: t("sign.app.verification.purpose.generic.description"), }
        end
      end

      def verification_cancel_link
        target = RpTargetLinkUri.normalize(params[:cancel_target])
        target = nil if target && !safe_verification_cancel_target?(target)
        { href: target || base_app_identity_path(ri: params[:ri]), label: t("actions.cancel") }
      end

      def safe_verification_cancel_target?(target)
        route = Rails.application.routes.recognize_path("#{request.base_url}#{target}", method: :get)
        controller = route.fetch(:controller)
        action = route.fetch(:action)
        return false unless controller.start_with?("base/app/") && controller != controller_path

        # Inspect the recognized Rails action without dispatching the cancellation target.
        # The routing branch may protect actions that are not signed return targets.
        target_controller = request.controller_class_for(controller)
        return false unless target_controller < Base::App::ApplicationController
        return false if target_controller.step_up_declarations.key?(action) && current_step_up_evidence.blank?

        return true if action == "index" && %w(
          base/app/sessions base/app/identity/sessions base/app/identity/passkeys base/app/identity/totps
        ).include?(controller)

        StepUpScopeCatalog::APP.values.none? { |pattern| pattern.match?(target) } || current_step_up_evidence.present?
      rescue ActionController::RoutingError
        false
      end

      def step_up_scope_purpose(scope, target)
        return unless StepUpScopeCatalog::APP[scope]&.match?(target)

        credential_scope_purpose(scope, target) || account_scope_purpose(scope)
      end

      def credential_scope_purpose(scope, target)
        case scope
        when "settings_email"
          if target.end_with?("/edit")
            { title: t("sign.app.verification.purpose.email.title"),
              description: t("sign.app.verification.purpose.email.description"), }
          else
            { title: t("sign.app.verification.purpose.email_list.title"),
              description: t("sign.app.verification.purpose.email_list.description"), }
          end
        when "settings_email_add"
          { title: t("sign.app.verification.purpose.email_add.title"),
            description: t("sign.app.verification.purpose.email_add.description"), }
        when "settings_telephone"
          { title: t("sign.app.verification.purpose.telephone.title"),
            description: t("sign.app.verification.purpose.telephone.description"), }
        when "settings_telephone_add"
          { title: t("sign.app.verification.purpose.telephone_add.title"),
            description: t("sign.app.verification.purpose.telephone_add.description"), }
        when "settings_passkey"
          { title: t("sign.app.verification.purpose.passkey_management.title"),
            description: t("sign.app.verification.purpose.passkey_management.description"), }
        when "settings_passkey_add"
          { title: t("sign.app.verification.purpose.passkey_enrollment.title"),
            description: t("sign.app.verification.purpose.passkey_enrollment.description"), }
        when "settings_secret_credential"
          { title: t("sign.app.verification.purpose.secret_management.title"),
            description: t("sign.app.verification.purpose.secret_management.description"), }
        when "settings_secret_view"
          { title: t("sign.app.verification.purpose.secret_view.title"),
            description: t("sign.app.verification.purpose.secret_view.description"), }
        when "settings_totp"
          { title: t("sign.app.verification.purpose.totp.title"),
            description: t("sign.app.verification.purpose.totp.description"), }
        when "settings_totp_add"
          { title: t("sign.app.verification.purpose.totp_add.title"),
            description: t("sign.app.verification.purpose.totp_add.description"), }
        end
      end

      def account_scope_purpose(scope)
        case scope
        when "settings_birthdate"
          { title: t("sign.app.verification.purpose.birthdate.title"),
            description: t("sign.app.verification.purpose.birthdate.description"), }
        when "settings_mfa"
          { title: t("sign.app.verification.purpose.mfa.title"),
            description: t("sign.app.verification.purpose.mfa.description"), }
        when "session_revoke_all"
          { title: t("sign.app.verification.purpose.sessions.title"),
            description: t("sign.app.verification.purpose.sessions.description"), }
        when "settings_social_link"
          { title: t("sign.app.verification.purpose.social_link.title"),
            description: t("sign.app.verification.purpose.social_link.description"), }
        when "settings_social_unlink"
          { title: t("sign.app.verification.purpose.social_unlink.title"),
            description: t("sign.app.verification.purpose.social_unlink.description"), }
        when "withdrawal"
          { title: t("sign.app.verification.purpose.withdrawal.title"),
            description: t("sign.app.verification.purpose.withdrawal.description"), }
        when "avatar_transfer_request"
          { title: t("sign.app.verification.purpose.avatar_transfer_request.title"),
            description: t("sign.app.verification.purpose.avatar_transfer_request.description"), }
        when "avatar_transfer_accept"
          { title: t("sign.app.verification.purpose.avatar_transfer_accept.title"),
            description: t("sign.app.verification.purpose.avatar_transfer_accept.description"), }
        when "avatar_transfer_cancel"
          { title: t("sign.app.verification.purpose.avatar_transfer_cancel.title"),
            description: t("sign.app.verification.purpose.avatar_transfer_cancel.description"), }
        when "oidc_authorization"
          { title: t("sign.app.verification.purpose.oidc_authorization.title"),
            description: t("sign.app.verification.purpose.oidc_authorization.description"), }
        end
      end

      def social_step_up_purpose(provider, unlink_confirmation:)
        if unlink_confirmation || BaseAppSocialIdentityPresenter.new(current_client).unreleased?(provider)
          { title: t("sign.app.verification.purpose.social_unlink.title"),
            description: t("sign.app.verification.purpose.social_unlink.description"), }
        else
          { title: t("sign.app.verification.purpose.social_link.title"),
            description: t("sign.app.verification.purpose.social_link.description"), }
        end
      end

      def step_up_method_available?
        policy = BaseStepUpMethodPolicy.for(realm: "app", security_mode_id: current_client.security_mode_id)
        available_step_up_methods(current_client).map(&:to_sym).intersect?(policy.keys)
      end

      def return_to_verified_page(return_target)
        redirect_to(return_target, status: :see_other, allow_other_host: false)
      end

      def start_rp_step_up(return_target, intent)
        RpStepUpStartIssuer.call(
          cell: RpCellBinding.for_client(oidc_client_id), access_state: browser_rp_access_state,
          actor: current_client, browser_binding: ensure_base_admission_browser_nonce!, return_target:,
          secret_intent: intent,
        )
      end

      def verification_request
        return [requested_rp_step_up_return_target, nil] unless params[:scope] == BaseAppSecretManagement::SCOPE

        pending = session[BaseAppSecretManagement::INTENT_SESSION_KEY]
        locator = params[:pt]
        unless pending.is_a?(Hash) && locator.is_a?(String) && /\A[A-Za-z0-9_-]{43}\z/.match?(locator) &&
            pending["session_ref"] == browser_rp_access_state.rp_session.public_id &&
            pending.fetch("expires_at") > Time.current.to_i &&
            ActiveSupport::SecurityUtils.secure_compare(pending.fetch("locator_digest"), Digest::SHA256.hexdigest(locator))
          raise ActionController::BadRequest, "Secret operation is not pending"
        end

        intent = SecretManagementIntentValue.new(
          action: pending.fetch("action"), target_ref: pending.fetch("target_ref"),
        )
        [pending.fetch("return_target"), intent]
      end

      def reuse_evidence?(return_target)
        return false if return_target == StepUpScopeCatalog::APP_MFA_CHALLENGE_PATH

        current_step_up_evidence.present?
      end

      def current_step_up_evidence
        StepUpEvidenceResolver.call(
          access_state: browser_rp_access_state, actor: current_client, cell: RpCellBinding.for_client(oidc_client_id),
        )
      end

      def requested_rp_step_up_return_target
        raw = params[:return_target]
        return "/identity" if raw.nil? && params[:pt].blank?

        target = raw.nil? ? resolve_step_up_pt(params[:pt]) : RpTargetLinkUri.normalize(raw)
        raise ActionController::BadRequest, "step-up return target is invalid" unless target

        target = RpTargetLinkUri.normalize(URI.parse(target).path)
        raise ActionController::BadRequest, "step-up return target is invalid" unless target

        target
      rescue URI::InvalidURIError
        raise ActionController::BadRequest, "step-up return target is invalid"
      end

      def step_up_requirement(scope:, **options)
        if scope == "settings_email"
          return_to = resolve_step_up_pt(params[:pt])
          path = URI.parse(return_to).path if return_to.present?
          match = %r{\A/identity/emails/([A-Za-z0-9_-]{21})/edit\z}.match(path.to_s)
          if match
            email = ClientEmail.find_by!(user_id: current_client.id, public_id: match[1])
            return super(scope: scope, **options.merge(resource_ref: email.public_id))
          end
        end

        if scope == "settings_totp"
          return_to = resolve_step_up_pt(params[:pt])
          path = URI.parse(return_to).path if return_to.present?
          match = %r{\A/identity/totps/([A-Za-z0-9_-]{21})\z}.match(path.to_s)
          if match
            credential = current_client.client_totp_credentials.find_by!(public_id: match[1])
            return super(scope: scope, **options.merge(resource_ref: credential.public_id))
          end
        end

        target = additional_step_up_target(scope)
        return super(scope: scope, **options.merge(resource_ref: target)) if target

        super
      end

      def additional_step_up_target(scope)
        return unless %w(settings_passkey settings_secret_credential settings_telephone).include?(scope)

        return_to = resolve_step_up_pt(params[:pt])
        path = URI.parse(return_to).path if return_to.present?
        issuance_match = %r{\A/secret_issuances/([A-Za-z0-9_-]{21})\z}.match(path.to_s)
        if issuance_match && %w(settings_passkey settings_secret_credential).include?(scope)
          issuance = ClientSecretIssuance.find_by!(
            public_id: issuance_match[1], client_id: current_client.id,
            browser_session_ref: current_session_token.public_id, sign_up_flow_ref: nil,
          )
          expected_scope = (issuance.origin == "manual") ? "settings_secret_credential" : "settings_passkey"
          raise ActionController::BadRequest, "Secret issuance scope mismatch" unless scope == expected_scope

          return issuance.public_id
        end
        case scope
        when "settings_passkey"
          match = %r{\A/identity/passkeys/([A-Za-z0-9_-]{21})\z}.match(path.to_s)
          return current_client.client_passkeys.active.find_by!(public_id: match[1]).public_id if match
        when "settings_secret_credential"
          match = %r{\A/identity/secrets/([A-Za-z0-9_-]{21})(?:/edit)?\z}.match(path.to_s)
          return current_client.client_secret_credentials.find_by!(public_id: match[1]).public_id if match
        when "settings_telephone"
          match = %r{\A/identity/telephones/([A-Za-z0-9_-]{21})/edit\z}.match(path.to_s)
          return current_client.client_telephones.find_by!(public_id: match[1]).public_id if match
        end
        nil
      end

      def actor_verification_path(**args)
        base_app_verification_path(**args)
      end
    end
  end
end
