# typed: false
# frozen_string_literal: true

require "test_helper"

class BaseOrgRpSignEntryTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  HOSTS = Rails.configuration.x.boot_config.fetch(:hosts)
  BASE_ORG_HOST = HOSTS.base_staff.host
  CLIENT_ID = RpCellBinding.fetch("rp_base_org").client_id

  test "GET sign renders a passive Org entry without creating a pending flow" do
    host! BASE_ORG_HOST
    before_count = RpBaseOrgLoginAttempt.count

    get "/sign", params: { ri: "jp" }

    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_equal before_count, RpBaseOrgLoginAttempt.count
    form = css_select("form").sole

    assert_equal "post", form["method"]
    assert_equal "/sign", URI.parse(form["action"]).path
    assert_nil cookies[BaseFapiSlotCookieValue::NAME]
  end

  test "POST sign reserves an Org attempt and sends opaque state and S256 through PAR" do
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    host!(BASE_ORG_HOST)
    https!
    get("/sign", params: { ri: "jp" })

    assert_response :success
    csrf_token = css_select("input[name='authenticity_token']").sole["value"]
    origin = Oidc::AcmeServiceOrigin.from_configured_host(HOSTS.visa_staff.host, default_scheme: "https")
    visa = BaseFapiVisaClient.new(origin:, realm: :org)
    location = URI("#{origin.origin}/oauth/authorize")
    location.query = URI.encode_www_form(
      client_id: CLIENT_ID, request_uri: "urn:ietf:params:oauth:request_uri:#{"r" * 43}",
    )
    pushed = []
    push =
      lambda do |**fields|
        pushed << fields
        location.to_s
      end
    visa.stub(:push, push) do
      BaseFapiVisaClient.stub(:new, visa) do
        post(
          "/sign", params: { ri: "jp", authenticity_token: csrf_token }, headers: {
            "Origin" => request.base_url, "Sec-Fetch-Site" => "same-origin",
          },
        )
      end
    end

    assert_response :see_other
    assert_equal location.to_s, response.location
    fields = pushed.sole
    state = fields.fetch(:state)
    handle = cookies[BaseFapiSlotCookieValue::NAME]
    attempt = RpBaseOrgLoginAttempt.find_by!(state_digest: Digest::SHA256.digest(state))

    assert_match(/\A[A-Za-z0-9_-]{43}\z/, state)
    assert_equal CLIENT_ID, attempt.client_id
    assert_equal origin.origin, attempt.issuer
    assert_equal "pending", attempt.status
    assert_equal RpBaseOrgLoginAttempt.handle_digest!(handle), attempt.handle_digest
    assert_equal "/oidc/callback", URI(fields.fetch(:redirect_uri)).path
    assert_equal attempt.nonce, fields.fetch(:nonce)
    assert_equal attempt.dpop_jkt, fields.fetch(:sender).thumbprint
    assert_equal Base64.urlsafe_encode64(Digest::SHA256.digest(attempt.verifier), padding: false),
                 fields.fetch(:challenge)
    assert_not RpLoginAttempt.exists?(state_digest: attempt.state_digest)
  ensure
    ActionController::Base.allow_forgery_protection = original
  end
end
