# frozen_string_literal: true

require "test_helper"

class Base::App::Sign::StandaloneCeremonyPagesTest < ActionDispatch::IntegrationTest
  setup do
    @host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! @host
    https!
  end

  test "the Sign entry renders one titled start form inside the standalone ceremony layout" do
    get base_app_sign_show_url(host: @host, ri: "jp")

    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_select "html[data-edition='app']"
    assert_select "main#main .ceremony h1", I18n.t("oidc_rp.entry.title")
    assert_select "p.ceremony-description", I18n.t("oidc_rp.entry.description")
    assert_select "form[method='post'][action='#{base_app_sign_create_path(ri: "jp")}']" do
      assert_select "input[name='authenticity_token']", 1
      assert_select "input[type='submit'][value='#{I18n.t("oidc_rp.entry.submit")}']", 1
    end
    assert_select "a.ceremony-button--secondary[href=?]", base_app_root_path(ri: "jp"),
                  text: I18n.t("oidc_rp.entry.cancel")
    assert_select "header.ceremony-header .ceremony-brand", /\A#{ENV.fetch("BRAND_NAME").upcase} APP\z/
    assert_select ".ceremony .ceremony-brand", false
    assert_select "footer.ceremony-footer small", "© #{Time.zone.today.year} #{ENV.fetch("BRAND_NAME")}"
    assert_select "script", false
  end

  test "Cancel returns to a valid target_link_uri and ignores an unsafe one" do
    get base_app_sign_show_url(host: @host, ri: "jp", target_link_uri: "/dashboard")

    assert_select "a.ceremony-button--secondary[href=?]", "/dashboard", text: I18n.t("oidc_rp.entry.cancel")

    get base_app_sign_show_url(host: @host, ri: "jp", target_link_uri: "https://evil.example/")

    assert_select "a.ceremony-button--secondary[href=?]", base_app_root_path(ri: "jp"),
                  text: I18n.t("oidc_rp.entry.cancel")
  end

  test "the Sign interruption offers sign-in again and the top page without a form" do
    get base_app_sign_interruption_url(host: @host, ri: "jp")

    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_select "main#main .ceremony h1", I18n.t("oidc_rp.interruption.title")
    assert_select "a.ceremony-button--primary", I18n.t("oidc_rp.interruption.sign_in")
    assert_select "a.ceremony-button--secondary[href=?]", base_app_root_path(ri: "jp"),
                  text: I18n.t("oidc_rp.interruption.top")
    assert_select "form", false
  end

  test "the Sign interruption carries a valid target to both retry and the way back" do
    get base_app_sign_interruption_url(host: @host, ri: "jp", target_link_uri: "/dashboard")

    assert_select "a.ceremony-button--primary[href=?]", base_app_sign_show_path(ri: "jp", target_link_uri: "/dashboard")
    assert_select "a.ceremony-button--secondary[href=?]", "/dashboard", text: I18n.t("oidc_rp.interruption.back")
  end

  test "the Sign interruption drops an unsafe target" do
    get base_app_sign_interruption_url(host: @host, ri: "jp", target_link_uri: "/sign/interruption")

    assert_select "a.ceremony-button--primary[href=?]", base_app_sign_show_path(ri: "jp")
    assert_select "a.ceremony-button--secondary[href=?]", base_app_root_path(ri: "jp")
  end

  test "a callback without a login slot still interrupts, with no target" do
    get base_app_oidc_callback_url(host: @host, ri: "jp", state: "s", code: "c")

    assert_response :see_other
    assert_equal base_app_sign_interruption_path(ri: "jp"), URI.parse(response.location).request_uri
  end
end
