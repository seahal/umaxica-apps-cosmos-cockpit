# typed: false
# frozen_string_literal: true

# Which page families may render the interactive theme and cookie-consent controls, and the
# same-origin endpoint each control talks to.
#
# `app`, `com`, and `org` name a preference domain. The decision is keyed by family and surface
# together; only pairs served by this application's Base routes are listed. Asking for another
# family or surface raises instead of guessing.
#
# The endpoint path is declared here and handed to the browser through the page chrome, so browser
# code never derives an API path from its own origin. Each path is origin-relative: the request stays
# on the host that holds the host-only preference credentials (adr/cookie-domain-scope-by-surface.md).
# Declaring a path here does not route it; the route contract tests hold each listed family's
# routes to these paths.
#
# See adr/preference-realm-jwt-and-host-bound-browser-binding.md.
module PreferenceBrowserControlsRegistry
  Controls = Data.define(:theme_endpoint_path, :cookie_endpoint_path)

  GUEST = Controls.new(
    theme_endpoint_path: "/api/v0/guest/experience/theme",
    cookie_endpoint_path: "/api/v0/browser/consent",
  )
  IDENTITY = Controls.new(
    theme_endpoint_path: "/api/v0/identity/experience/theme",
    cookie_endpoint_path: "/api/v0/browser/consent",
  )
  MATRIX = {
    "base" => { "app" => IDENTITY, "com" => GUEST, "org" => IDENTITY }.freeze,
  }.freeze

  module_function

  def fetch(family:, surface:, signed_in: false)
    surfaces =
      MATRIX.fetch(family.to_s) do
        raise KeyError, "no preference browser controls declared for family #{family.inspect}"
      end

    identity_controls =
      surfaces.fetch(surface.to_s) do
        raise KeyError, "no preference browser controls declared for #{family}/#{surface.inspect}"
      end
    signed_in ? identity_controls : GUEST
  end
end
