# typed: false
# frozen_string_literal: true

module Base
  module App
    module Registration
      # H1 receiver: authenticated ciphertext and detached signature, carried through Jump.
      class StartsController < Base::App::BareController
        include ::CommonRedirect
        include ::JumpRtReturnVerification
        include ::ClientRegistrationHandoffReceiving

        AUTHENTICATION_MODE = :bare
        HANDOFF_KIND = "start"
        QUERY_FIELDS = %w(h s).freeze
        IDENTIFIER_LIMIT = 10
        IDENTIFIER_WINDOW = 1.hour

        rescue_from RateLimit::CounterUnavailable, with: :rate_limit_unavailable

        rate_limit to: 20, within: 1.minute, by: -> { request.remote_ip }, scope: "base_app_registration_start",
                   name: "registration_start", store: required_rate_limit_store,
                   with: -> { render_rate_limited(retry_after: 60) }

        public

        def show
          prepare_handoff_response!
          if request.head? || !navigation_request? || request.headers["Sec-Purpose"].to_s.match?(/prefetch|prerender/i)
            return refuse_handoff!(:bad_request, HANDOFF_KIND, "invalid_navigation")
          end
          return verify_jump_return_rt! if jump_return_rt_request?
          return refuse_handoff!(:service_unavailable, HANDOFF_KIND, "unavailable") unless
            FeatureFlags.enabled?(AVAILABILITY_FLAG)
          return refuse_handoff!(:bad_request, HANDOFF_KIND, "url_too_long") unless request_url_within_jump_limit?

          claims = encrypted_email_claims!
          secret = SecureRandom.urlsafe_base64(BROWSER_SECRET_BYTES)
          committer = ClientRegistrationStartCommitter.new(
            claims:, browser_secret_digest: presented_browser_secret_digest,
            new_browser_secret_digest: Digest::SHA256.hexdigest(secret),
            experience_host: request.host, experience_reference: cookies["__Host-experience"],
          )
          return render_rate_limited(retry_after: IDENTIFIER_WINDOW.to_i) if identifier_limit_reached?(committer)

          result = committer.call!
          return answer_replay!(HANDOFF_KIND, claims) if result.replay?

          install_registration_cookie!(secret, result.registration) if %w(started completed).include?(result.reason)
          deliver_answer!(result, HANDOFF_KIND, claims)
        rescue BaseAppEmailH1Message::Unavailable, ClientRegistrationStartCommitter::EnforcementUnavailable
          refuse_handoff!(:service_unavailable, HANDOFF_KIND, "unavailable")
        rescue BaseAppEmailH1Message::Invalid, ClientRegistrationStartCommitter::MalformedIdentifier, ArgumentError
          refuse_handoff!(:bad_request, HANDOFF_KIND, "invalid_identifier")
        end

        private

        def encrypted_email_claims!
          pairs = URI.decode_www_form(request.query_string)
          names = pairs.map(&:first)
          raise BaseAppEmailH1Message::Invalid, "invalid H1 query" unless names.sort! == QUERY_FIELDS

          fields = pairs.to_h
          jwks = OidcOpJwksClient.for_jwks_uri(ClientRegistrationPeerValue.auth_jwks_uri)
          claims = BaseAppEmailH1Message.new(jwks_client: jwks).verify_and_decrypt(
            envelope: fields.fetch("h"), signature: fields.fetch("s"),
          )
          checked = ClientRegistrationHandoffVerifier.new(
            kind: HANDOFF_KIND, token: nil, issuer: ClientRegistrationPeerValue.auth_origin,
            audience: ClientRegistrationPeerValue.base_origin, jwks_client: jwks,
          ).validate_authenticated_claims(claims)
          unless checked.verified? && checked.claims.fetch("mth").in?(%w(email google apple))
            raise BaseAppEmailH1Message::Invalid, "invalid H1 claims"
          end

          raise BaseAppEmailH1Message::Invalid, "binding reference mismatch" unless
            checked.claims.fetch("cer").byteslice(0, 22) == params[:binding_ref]

          checked.claims
        end

        # Counted after verification so that unsigned junk cannot exhaust a person's identifier.
        def identifier_limit_reached?(committer)
          key = "base_app_registration_identifier:#{committer.identifier_bucket}"
          self.class.required_rate_limit_store.increment(key, 1, expires_in: IDENTIFIER_WINDOW) > IDENTIFIER_LIMIT
        end

        def rate_limit_unavailable
          prepare_handoff_response!
          refuse_handoff!(:service_unavailable, HANDOFF_KIND, "rate_limit_unavailable")
        end
      end
    end
  end
end
