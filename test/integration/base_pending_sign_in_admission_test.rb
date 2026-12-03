# frozen_string_literal: true

require "test_helper"

class BasePendingSignInAdmissionTest < ActionDispatch::IntegrationTest
  fixtures :clients, :operators

  test "App and Org pending references require the issuing realm and original browser slot" do
    { app: clients(:one), org: operators(:one) }.each do |realm, actor|
      original_slot = SecureRandom.urlsafe_base64(32, false)
      pending_reference = SecureRandom.urlsafe_base64(32, false)
      model = RpLoginAttemptPersistence.model_for(realm)
      host = "base.#{realm}.localhost"
      attempt =
        model.superclass.connected_to(role: :writing) do
          model.create!(
            client_id: model::CLIENT_ID, issuer: "https://visa.umaxica.#{realm}",
            handle_digest: model.handle_digest!(original_slot), state_digest: SecureRandom.random_bytes(32),
            nonce: SecureRandom.urlsafe_base64(32, false), verifier: SecureRandom.urlsafe_base64(32, false),
            sender_key_version: "test-signing-version", dpop_jkt: "test-sender-thumbprint",
            return_path: "/dashboard", status: "exchanging", expires_at: model.database_now + 10.minutes,
          )
        end
      pending =
        BaseSignInCompletionWriter.new(realm:).create!(
          attempt:, reservation_public_id: PublicId.generate, subject_ref: actor.public_id,
          browser_reference_digest: Digest::SHA256.digest(pending_reference), deadline_at: attempt.expires_at,
          review_required: true, offered_review: { "theme" => { "account" => "system", "browser" => "dark" } },
        )
      open_session do |browser|
        other_realm = (realm == :app) ? :org : :app
        browser.host!("base.#{other_realm}.localhost")
        browser.https!
        browser.cookies[BasePendingSignIn::COOKIE] = pending_reference
        browser.cookies[BaseFapiSlotCookieValue::NAME] = original_slot

        browser.get("/sign/in/review/edit", params: { ri: "jp" })

        assert_equal 401, browser.response.status
        assert_nil browser.cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      end

      open_session do |browser|
        browser.host!(host)
        browser.https!
        browser.cookies[BasePendingSignIn::COOKIE] = pending_reference
        browser.get("/sign/in/review/edit", params: { ri: "jp" })

        assert_equal 401, browser.response.status
        browser.cookies[BasePendingSignIn::COOKIE] = pending_reference
        browser.cookies[BaseFapiSlotCookieValue::NAME] = original_slot

        browser.get("/sign/in/review/edit", params: { ri: "jp" })

        assert_equal 200, browser.response.status
        assert_includes browser.response.body, "base/#{realm}/sign/in/pending"
        assert_nil browser.cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]

        browser.get("/identity/experience", params: { ri: "jp" })

        assert_equal 401, browser.response.status
        browser.get("/dashboard", params: { ri: "jp" })

        assert_equal 303, browser.response.status
        assert_equal "/sign", URI(browser.response.location).path
        browser.patch("/sign/in/review", params: { ri: "jp", revision: pending.revision, skip: true })

        assert_equal 303, browser.response.status
        assert_equal "selection", pending.reload.state
        assert_empty pending.class.preload(:staging).find(pending.id).staging.review_values
        assert_nil browser.cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      end
    end
  end
end
