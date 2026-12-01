# typed: false
# frozen_string_literal: true

require "test_helper"

class PreferenceWriteBoundaryTest < ActiveSupport::TestCase
  REALM_MODELS = {
    com: ComPreference,
    app: AppPreference,
    org: OrgPreference,
  }.freeze

  test "accepts the closed operation set on the owning surface" do
    {
      "base/com" => :com, "base/app" => :app, "base/org" => :org,
    }.each do |surface_key, realm|
      result = PreferenceWriteBoundary.authorize!(
        surface_key: surface_key, operation: :save, realm_model: REALM_MODELS.fetch(realm),
      )

      assert_equal realm, result[:realm]
      assert_equal :save, result[:operation]
    end
  end

  test "does not authorize preference writers outside owned surfaces" do
    assert_raises(PreferenceWriteBoundary::UnsupportedSurfaceError) do
      PreferenceWriteBoundary.authorize!(
        surface_key: "other/app", operation: :save, realm_model: AppPreference,
      )
    end

    %i(sign_in sign_out).each do |operation|
      assert_raises(PreferenceWriteBoundary::UnsupportedOperationError) do
        PreferenceWriteBoundary.authorize!(
          surface_key: "base/app", operation:, realm_model: AppPreference,
        )
      end
    end
  end

  test "refuses an operation outside the closed enumeration" do
    error =
      assert_raises(PreferenceWriteBoundary::UnsupportedOperationError) do
        PreferenceWriteBoundary.authorize!(
          surface_key: "base/com", operation: :purge, realm_model: ComPreference,
        )
      end

    assert_match(/unsupported preference operation/, error.message)
  end

  test "refuses a removed sign-in operation" do
    error =
      assert_raises(PreferenceWriteBoundary::UnsupportedOperationError) do
        PreferenceWriteBoundary.authorize!(
          surface_key: "base/app", operation: :sign_in, realm_model: AppPreference,
        )
      end

    assert_match(/unsupported preference operation/, error.message)
  end

  test "refuses an unlisted surface entirely" do
    error =
      assert_raises(PreferenceWriteBoundary::UnsupportedSurfaceError) do
        PreferenceWriteBoundary.authorize!(
          surface_key: "other/org", operation: :save, realm_model: OrgPreference,
        )
      end

    assert_equal "other/org", error.message
  end

  test "refuses a surface that names another realm's model class" do
    error =
      assert_raises(PreferenceWriteBoundary::UnsupportedSurfaceError) do
        PreferenceWriteBoundary.authorize!(
          surface_key: "base/com", operation: :save, realm_model: OrgPreference,
        )
      end

    assert_match(/may not write/, error.message)
  end

  test "refuses a lookalike model name and a missing model" do
    ["Other::ComPreference", "ComPreferencePreference", "", nil].each do |model|
      assert_raises(PreferenceWriteBoundary::UnsupportedSurfaceError) do
        PreferenceWriteBoundary.authorize!(surface_key: "base/com", operation: :save, realm_model: model)
      end
    end
  end

  test "Phase 1 controllers cannot write to the legacy Preference boundary" do
    [
      [Base::App::Guest::Experience::ThemesController, "update", "base/app", :save, AppPreference],
      [Base::Com::Browser::ConsentsController, "update", "base/com", :save, ComPreference],
      [Base::Org::Identity::ExperiencesController, "destroy", "base/org", :reset, OrgPreference],
    ].each do |controller, action, surface_key, operation, realm_model|
      assert_raises(PreferenceWriteBoundary::UnsupportedSurfaceError) do
        PreferenceWriteBoundary.authorize_writer!(controller:, action:, surface_key:, operation:, realm_model:)
      end
    end
  end

  test "the legacy writer refuses cross-realm calls and sign-in operations" do
    assert_raises(PreferenceWriteBoundary::UnsupportedSurfaceError) do
      PreferenceWriteBoundary.authorize_writer!(
        controller: Base::App::Browser::ConsentsController, action: "update", surface_key: "base/org",
        operation: :save, realm_model: OrgPreference,
      )
    end

    assert_raises(PreferenceWriteBoundary::UnsupportedOperationError) do
      PreferenceWriteBoundary.authorize_writer!(
        controller: Base::App::Browser::ConsentsController, action: "update", surface_key: "base/app",
        operation: :sign_in, realm_model: AppPreference,
      )
    end
  end
end
