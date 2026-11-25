# frozen_string_literal: true

require "test_helper"

class ClientWithdrawalRetiredRoutesTest < ActionDispatch::IntegrationTest
  test "the former withdrawal and ceremony endpoints cannot be reached" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_service.host

    get "/identity/withdrawal/edit"
    assert_response :not_found

    post "/identity/withdrawal"
    assert_response :not_found

    delete "/identity/withdrawal"
    assert_response :not_found

    get "/identity/withdrawal/session/new"
    assert_response :not_found

    post "/identity/withdrawal/session"
    assert_response :not_found

    delete "/identity/withdrawal/session"
    assert_response :not_found

    get "/identity/privacy/erasure/status"
    assert_response :not_found
  end
end
