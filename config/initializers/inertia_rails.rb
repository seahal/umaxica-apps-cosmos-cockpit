# typed: false
# frozen_string_literal: true

# Every other option stays at the inertia_rails default. See adr/inertia-rails-thin-adapter.md.
InertiaRails.configure do |config|
  # One value per deployment: it is derived from the Vite sources, never from the request host.
  config.version = ViteRuby.digest
  config.encrypt_history = true
  config.always_include_errors_hash = true
  config.use_data_inertia_head_attribute = true
  config.use_script_element_for_initial_page = true
end

# DevTools records request URLs and props, redacting only a fixed key list, so it runs in
# development alone. Pinning the value here also ignores INERTIA_DEVTOOLS_ENABLED elsewhere.
InertiaRails::Devtools.config.enabled = Rails.env.development?

# inertia_rails writes a JavaScript-readable `XSRF-TOKEN` cookie on every HTML response unless the
# CSRF strategy is `:header_only`. The gem fixes its name, so it can never carry the `__Host-`
# prefix. Inertia requests send `X-CSRF-Token` from the `csrf-token` meta tag instead
# (src/inertia/surface.ts), so no controller issues that cookie. Prepended onto
# ActionController::Base because several surface controllers do not inherit ApplicationController.
module InertiaXsrfCookieSuppression
  private

  def forgery_protection_header_only?
    true
  end
end

ActiveSupport.on_load(:action_controller_base) { prepend InertiaXsrfCookieSuppression }
