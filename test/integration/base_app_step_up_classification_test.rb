# frozen_string_literal: true

require "test_helper"

class BaseAppStepUpClassificationTest < ActiveSupport::TestCase
  # Ceremony callbacks consume bound authority and do not start a second Step-Up.
  C3 = {
    "accounts" => %w(index show),
    "api/v0/identity/experience/themes" => %w(show update),
    "api/v0/identity/notification/web_pushes" => %w(show update),
    "avatars" => %w(index show),
    "billings" => %w(index),
    "dashboard_avatar_images" => %w(show),
    "group_avatar_memberships" => %w(create destroy update),
    "groups" => %w(create destroy index update),
    "identities" => %w(show),
    "identity/activities" => %w(index),
    "identity/experience/calendars" => %w(edit update),
    "identity/experience/clocks" => %w(edit update),
    "identity/experience/currencies" => %w(edit update),
    "identity/experience/densities" => %w(edit update),
    "identity/experience/languages" => %w(edit update),
    "identity/experience/motions" => %w(edit update),
    "identity/experience/paginations" => %w(edit update),
    "identity/experience/regions" => %w(edit update),
    "identity/experience/screens" => %w(edit update),
    "identity/experience/themes" => %w(edit update),
    "identity/experience/timezones" => %w(edit update),
    "identity/experiences" => %w(destroy edit show),
    "identity/email/enrollment/completions" => %w(create show),
    "identity/telephone/enrollment/completions" => %w(create show),
    "identity/totp/enrollment/completions" => %w(create show),
    "identity/mfa/challenges" => %w(show),
    "identity/mfa/resets" => %w(show),
    "identity/notifications" => %w(edit update),
    "identity/passkey/enrollment/completions" => %w(create show),
    "identity/passkeys" => %w(index),
    "identity/sessions" => %w(index),
    "identity/social/completions" => %w(create show),
    "identity/social/preparations" => %w(create show),
    "identity/standings" => %w(show),
    "identity/totps" => %w(index),
    "organizations" => %w(index show),
    "organizations/groups" => %w(index show),
    "organizations/memberships" => %w(create destroy edit index new show update),
    "personas" => %w(index show),
    "roots" => %w(show),
    "selectors" => %w(show update),
    "sessions" => %w(index),
    "sign/in/arrivals" => %w(show),
    "switchers" => %w(show update),
    "verification/oidc/callbacks" => %w(show),
    "verifications" => %w(create show),
    "welcomes" => %w(show),
  }.freeze

  test "each private Base App browser route has exactly one catalogued Step-Up classification" do
    routes = Rails.application.routes.routes.map(&:defaults).filter_map do |defaults|
      defaults.values_at(:controller, :action) if defaults[:controller]&.start_with?("base/app/")
    end.uniq
    classified = 0
    routes.each do |path, action|
      controller = "#{path.camelize}Controller".safe_constantize
      owner_transfer = path == "base/app/api/v0/avatar/avatar_ownership_transfers"
      private_route = controller&.respond_to?(:authentication_mode_for) &&
        controller.authentication_mode_for(action) == :private
      next unless owner_transfer || private_route

      declaration = controller.step_up_declarations[action]
      c3 = C3.fetch(path.delete_prefix("base/app/"), []).include?(action)

      assert_operator c3, :^, declaration.present?, "#{path}##{action} must have exactly one Step-Up class"
      assert_includes StepUpScopeCatalog::APP, declaration.fetch(:scope), "#{path}##{action}" if declaration
      classified += 1
    end

    assert_operator classified, :>, 0
  end

  test "the five credential families have conventional resource routes" do
    routes = Rails.application.routes.routes
    %w(emails telephones totps passkeys secrets).each do |kind|
      collection = "/identity/#{kind}"
      member = "#{collection}/:id"
      {
        ["GET", collection] => "index",
        ["GET", "#{collection}/new"] => "new",
        ["POST", collection] => "create",
        ["GET", member] => "show",
        ["GET", "#{member}/edit"] => "edit",
        ["PATCH", member] => "update",
        ["DELETE", member] => "destroy",
      }.each do |(verb, path), action|
        route =
          routes.find do |candidate|
            candidate.verb == verb && candidate.path.spec.to_s == "#{path}(.:format)" &&
              candidate.defaults[:controller]&.match?(%r{\Abase/app/(?:identity/)?#{kind}\z})
          end

        assert_equal action, route&.defaults&.fetch(:action), "#{verb} #{path}"
      end
    end
  end
end
