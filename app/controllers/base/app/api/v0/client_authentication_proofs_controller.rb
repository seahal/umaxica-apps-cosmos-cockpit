# typed: false
# frozen_string_literal: true

module Base
  module App
    module Api
      module V0
        # Narrow Access-to-Governance credential authority API. Authentication is a PS256 request
        # JWT with an exact operation/audience, not a browser cookie or an ambient session.
        class ClientAuthenticationProofsController < Base::App::BareController
          include ::MachineJsonNegotiation

          AUTHENTICATION_MODE = :bare
          MAXIMUM_BODY_BYTES = 32.kilobytes
          MAXIMUM_TOKEN_BYTES = 16_384
          RATE_LIMIT_PER_MINUTE = 120

          before_action :disable_machine_json_response_cache
          before_action :refuse_unless_machine_json_acceptable

          rate_limit(
            to: RATE_LIMIT_PER_MINUTE,
            within: 1.minute,
            by: -> { request.remote_ip },
            scope: "base_app_client_authentication_proof",
            name: "client_authentication_proof",
            store: rate_limit_store,
            with: -> { render json: { error: "temporarily_unavailable" }, status: :too_many_requests },
          )

          public

          def create
            return render_invalid_request if invalid_http_request?

            token = request.request_parameters.fetch("request_jwt", nil)
            return render_invalid_request unless valid_token?(token)

            result = ClientAuthenticationProofCoordinator.call!(token:)
            if result.unavailable?
              Rails.logger.info(
                JitLogEvent.format(
                  "base.client_authentication_proof.unavailable",
                  reason: result.reason,
                ),
              )
              return render_unavailable
            end
            return render_invalid_request unless result.verified?

            render json: { response_jwt: result.response_jwt }, status: :ok
          rescue ActionController::ParameterMissing, JSON::ParserError, KeyError, ArgumentError
            render_invalid_request
          rescue RateLimit::CounterUnavailable
            Rails.logger.info(
              JitLogEvent.format("base.client_authentication_proof.unavailable", reason: "counter_unavailable"),
            )
            render_unavailable
          rescue ActiveRecord::ActiveRecordError => e
            Rails.logger.error(
              JitLogEvent.format("base.client_authentication_proof.unavailable", error_class: e.class.name),
            )
            render json: { error: "temporarily_unavailable" }, status: :service_unavailable
          end

          private

          def invalid_http_request?
            request.head? || !request.post? || request.media_type != "application/json" ||
              request.raw_post.bytesize > MAXIMUM_BODY_BYTES
          end

          def valid_token?(token)
            token.is_a?(String) && token.bytesize.between?(1, MAXIMUM_TOKEN_BYTES)
          end

          def render_unavailable
            render json: { error: "temporarily_unavailable" }, status: :service_unavailable
          end

          def render_invalid_request
            render json: { error: "invalid_request" }, status: :bad_request
          end
        end
      end
    end
  end
end
