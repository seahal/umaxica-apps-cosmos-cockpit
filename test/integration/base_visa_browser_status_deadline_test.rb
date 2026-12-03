# frozen_string_literal: true

require "test_helper"

class BaseVisaBrowserStatusDeadlineTest < ActionDispatch::IntegrationTest
  %i(app org).each do |realm|
    %i(outage positive stop replacement absolute_cap credential_cap missing expired clock_rewind delayed
       lease_busy valkey_unavailable).each do |scenario|
      test "#{realm} handles #{scenario} only when a protected request reaches the existing Visa deadline" do
        cell = RpCellBinding.fetch("rp_base_#{realm}")
        host! ENV.fetch((realm == :app) ? "PUBLIC_BASE_SERVICE_URL" : "PUBLIC_BASE_STAFF_URL")
        https!
        visa_host = Rails.configuration.x.boot_config.fetch(:hosts)
        issuer_host = (realm == :app) ? visa_host.visa_service.host : visa_host.visa_staff.host
        issuer = Oidc::AcmeServiceOrigin.from_configured_host(issuer_host, default_scheme: "https").origin
        now = ((realm == :app) ? RpBaseAppSession : RpBaseOrgSession).database_now
        deadline = now + 300.seconds
        absolute_expires_at = (scenario == :absolute_cap) ? deadline + 10.seconds : now + 1.hour
        digest = Digest::SHA256.hexdigest("#{realm}-browser-visa-status-deadline")
        callback_fields = {
          cell:,
          issuer:,
          subject: ((realm == :app) ? Client.first! : Operator.first!).public_id,
          sid: "#{realm}-browser-visa-status-deadline",
          absolute_expires_at:,
          id_token_jti_digest: digest,
          id_token_expires_at: now + 2.minutes,
          authentication_evidence: {
            "acr" => "urn:umaxica:base:normal",
            "amr" => ["webauthn"],
            "auth_time" => now.to_i,
            "id_token_jti_digest" => digest,
          },
        }
        callback = RpCallbackCommitter.call(**callback_fields)

        assert_predicate callback, :success?
        session = callback.session
        cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = session.public_id
        visa = BaseFapiVisaClient.new(
          origin: Oidc::AcmeServiceOrigin.from(issuer, default_scheme: "https"), realm:,
        )
        record = session.class.connection_class_for_self
        session.update!(visa_status_valid_until: deadline)
        token = "fixture-periodic-refresh"
        refresh_class = (realm == :app) ? RpBaseAppSessionRefreshToken : RpBaseOrgSessionRefreshToken
        expiry = { credential_cap: deadline + 15.seconds, expired: deadline }.fetch(scenario, deadline + 1.hour)
        refresh_class.create!(rp_session: session, refresh_token: token, refresh_expires_at: expiry) unless
          scenario == :missing
        checked_at = deadline - 0.000001
        database_time = checked_at
        requests = []
        renewal =
          lambda do |**query|
            requests << query
            case scenario
            when :outage
              raise BaseFapiVisaClient::ExchangeFailed, "Visa unavailable"
            when :stop
              next BaseFapiVisaClient::RefreshResult.new(
                outcome: :invalid_grant, access_lifetime: nil, refresh_credential: nil,
              )
            when :replacement
              replacement = BaseFapiVisaClient::RefreshCredential.new(
                token: "replacement-fixture",
                expires_at: deadline + 20.seconds,
              )
              next BaseFapiVisaClient::RefreshResult.new(
                outcome: :renewed, access_lifetime: 45, refresh_credential: replacement,
              )
            when :clock_rewind
              database_time = deadline - 1.second
            when :delayed
              database_time = deadline + 46.seconds
            end
            BaseFapiVisaClient::RefreshResult.new(outcome: :renewed, access_lifetime: 45, refresh_credential: nil)
          end

        if scenario == :stop
          fresh_digest = Digest::SHA256.hexdigest("#{digest}-other")
          fresh_evidence = callback_fields.fetch(:authentication_evidence).merge("id_token_jti_digest" => fresh_digest)
          fresh_callback = RpCallbackCommitter.call(
            **callback_fields.merge(
              sid: "#{realm}-newer-login", id_token_jti_digest: fresh_digest, authentication_evidence: fresh_evidence,
            ),
          )
          fresh_credential = refresh_class.create!(
            rp_session: fresh_callback.session, refresh_token: "fresh-fixture",
            refresh_expires_at: expiry,
          )
        end

        record.stub(:database_writer_available?, false) do
          BaseFapiVisaClient.stub(:new, visa) { get "/dashboard?ri=jp" }
        end

        assert_response :service_unavailable
        assert_equal "no-store", response.headers["Cache-Control"]

        record.stub(:database_now, -> { database_time }) do
          BaseFapiVisaClient.stub(:new, visa) do
            visa.stub(:refresh, renewal) do
              get "/dashboard?ri=jp"

              assert_response :redirect
              assert_equal "/selector", URI.parse(response.location).path
              assert_empty requests

              database_time = deadline
              case scenario
              when :lease_busy
                BaseVisaStatusLeaseAdapter.new.synchronize(cell: cell.client_id, session_id: session.public_id) do
                  get("/dashboard?ri=jp")
                end
              when :valkey_unavailable
                unavailable = ->(**) { raise Umaxica::Valkey::Unavailable, "Valkey unavailable" }
                Umaxica::Valkey::Connection.stub(:new, unavailable) { get("/dashboard?ri=jp") }
              else
                get("/dashboard?ri=jp")
              end

              extended = { positive: 45, absolute_cap: 10, credential_cap: 15, replacement: 20 }[scenario]
              expected_deadline = extended ? deadline + extended.seconds : deadline
              expected = extended ? "/selector" : "/sign"

              assert_response :redirect
              assert_equal expected, URI.parse(response.location).path
              assert_equal expected_deadline, session.reload.visa_status_valid_until
              assert_equal scenario != :stop, session.active?(now: deadline)

              skipped = scenario.in?(%i(lease_busy valkey_unavailable missing expired))
              expected_requests = skipped ? [] : [{ refresh_token: token, started_at: deadline }]

              assert_equal expected_requests, requests
              if scenario == :stop
                assert_not refresh_class.exists?(rp_session: session)
                assert_predicate fresh_callback.session.reload, :active?
                assert_equal "fresh-fixture", fresh_credential.reload.refresh_token
              elsif scenario == :replacement
                replacement = refresh_class.find_by!(rp_session: session)

                assert_equal "replacement-fixture", replacement.refresh_token
                assert_equal expected_deadline, replacement.refresh_expires_at
              end

              if scenario.in?(%i(outage missing expired))
                database_time = deadline + 0.000001
                get "/dashboard?ri=jp"

                assert_response :see_other
                assert_equal "/sign", URI.parse(response.location).path
                assert_equal deadline, session.reload.visa_status_valid_until
              end
            end
          end
        end
      end
    end
  end
end
