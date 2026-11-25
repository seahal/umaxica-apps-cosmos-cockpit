# frozen_string_literal: true

module Base
  module App
    module Identity
      module Social
        class CompletionsController < ::Base::App::Identity::BaseController
          include ::SocialLinkBrowserBinding

          AUTHENTICATION_MODE = :private

          declare_authentication_mode! :private
          layout "standalone_ceremony"
          before_action :protect_completion_response

          before_action :verify_social_link_form, only: :create

          public

          def show
            authorize!(current_client, to: :update?)
            handle = flow_handle
            digest = browser_digest
            return head :not_found unless handle && digest

            attempt, candidate = read_bound_candidate(handle, digest)
            return head :not_found unless attempt
            return redirect_to(provider_path(attempt.provider), status: :see_other) unless candidate

            reference = RpSocialLinkReferencesValue.result_reference(
              attempt_digest: attempt.attempt_ref_digest, candidate_digest: candidate.candidate_digest,
            )
            return head :not_found unless ActiveSupport::SecurityUtils.secure_compare(
              Digest::SHA256.digest(reference), candidate.result_ref_digest,
            )

            render :show, locals: { provider: attempt.provider.capitalize, handle:, reference: }
          end

          def create
            authorize!(current_client, to: :update?)
            handle = flow_handle
            reference = params[:result_ref]
            return head :not_found unless handle && browser_digest && reference.is_a?(String) &&
              RpSocialLinkReferencesValue::FORMAT.match?(reference)

            result = RpSocialLinkFinalizer.call(
              actor: current_client, rp_session: browser_rp_access_state.rp_session,
              browser_binding: social_link_browser_binding, **handle, result_ref: reference,
            )
            return redirect_to(provider_path(result.provider), status: :see_other) if result.provider

            render plain: t("base.shared.identity.social_identities.link_refused"), status: :unprocessable_content
          end

          private

          def flow_handle
            id = params[:flow_id]
            version = params[:flow_version]
            return unless id.is_a?(String) && ClientAuthApiRequestVerifier::PUBLIC_ID_FORMAT.match?(id) &&
              version.is_a?(String) && /\A[1-9][0-9]?\z/.match?(version)

            { flow_id: id, flow_version: version.to_i }
          end

          def browser_digest
            binding = social_link_browser_binding
            return unless binding

            RpSocialLinkReferencesValue.browser_digest(binding)
          end

          def read_bound_candidate(handle, digest)
            RpBaseAppRecord.connected_to(role: :writing) do
              attempt = RpSocialLinkAttempt.find_by(
                public_id: handle.fetch(:flow_id), rp_session_id: browser_rp_access_state.rp_session.id,
                version: handle.fetch(:flow_version), browser_binding_digest: digest,
              )
              next unless attempt

              terminal = %w(cancelled expired refused completed).include?(attempt.state)
              if terminal || attempt.expires_at <= RpBaseAppRecord.database_now
                next [attempt, nil]
              end
              next unless attempt.state == "candidate_received"

              [attempt, RpSocialLinkCandidate.find_by!(attempt_id: attempt.id)]
            end
          end

          def provider_path(provider)
            base_app_identity_social_path(provider, ri: params[:ri])
          end

          def protect_completion_response
            response.set_header("Cache-Control", "private, no-store")
            response.set_header("Referrer-Policy", "no-referrer")
          end
        end
      end
    end
  end
end
