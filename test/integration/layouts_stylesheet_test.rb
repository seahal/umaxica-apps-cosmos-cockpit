# typed: false
# frozen_string_literal: true

require "test_helper"

class StylesheetTagsTest < ActiveSupport::TestCase
  self.fixture_table_names = []

  # One Inertia layout per user-facing FQDN, each loading only its own surface entrypoint.
  INERTIA_LAYOUTS = %w(
    base/app base/com base/org tech/org
  ).to_h do |surface|
    family, boundary = surface.split("/")
    ["app/views/layouts/#{surface}/inertia.html.erb", "entrypoints/inertia/#{family}_#{boundary}.tsx"]
  end.freeze

  TURNSTILE_LAYOUTS = %w(
    app/views/layouts/base/app/inertia.html.erb
    app/views/layouts/base/com/inertia.html.erb
    app/views/layouts/base/org/inertia.html.erb
  ).freeze

  FORBIDDEN_TAILWIND_FRAGMENTS = %w(
    bg-
    border-
    flex
    font-
    gap-
    inset-
    justify-
    min-h-screen
    opacity-
    p-
    rounded
    shadow
    space-
    text-
    hover:
  ).freeze

  test "Inertia layouts stay Vite-owned and free of layout-level hacks" do
    INERTIA_LAYOUTS.each do |path, entrypoint|
      contents = Rails.root.join(path).read

      assert_includes contents, %(vite_typescript_tag "#{entrypoint}"), "missing Vite entrypoint in #{path}"
      assert_not_includes contents, "javascript_importmap_tags", "Inertia layout must not load Importmap: #{path}"
      assert_includes contents, "<meta charset=\"utf-8\">", "missing charset meta tag in #{path}"
      assert_includes contents, "display_meta_tags", "missing title metadata helper in #{path}"
      assert_not_includes contents, "content_for", "layout #{path} must not use content_for"
      assert_not_includes contents, "yield :head", "layout #{path} must not use named head yields"
      assert_not_includes contents, "yield :nav_links", "layout #{path} must not use named nav yields"
      assert_not_includes contents, "yield :root_link", "layout #{path} must not use named root yields"
      assert_not_includes contents, "yield :footer_links", "layout #{path} must not use named footer yields"
      assert_not_includes contents, "t(..., default:", "layout #{path} must not use i18n defaults"
      assert_not_includes contents, "surface =", "layout #{path} must not define a surface variable"
      assert_not_includes contents, "tld =", "layout #{path} must not define a tld variable"
      assert_not_includes contents, "vite_entrypoint =", "layout #{path} must not define a vite entrypoint variable"
      assert_no_match(
        /\b\w+_path\s*=\s*/,
        contents,
        "layout #{path} must not precompute route helpers",
      )
      assert_no_match(
        /class="[^"]*(?:#{FORBIDDEN_TAILWIND_FRAGMENTS.join("|")})[^"]*"/,
        contents,
        "layout #{path} must not carry Tailwind utility classes",
      )
    end
  end

  test "Base inertia layouts own turnstile api loading" do
    TURNSTILE_LAYOUTS.each do |path|
      contents = Rails.root.join(path).read

      assert_includes contents, 'render "layouts/shared/cloudflare_turnstile_api"',
                      "Turnstile API loading must be layout-owned in #{path}"
    end
  end

  test "application-owned importmap entrypoints remain available" do
    assert_predicate Rails.root.join("config/importmap.rb"), :file?
    assert_not Rails.root.join("bin/importmap").exist?, "legacy bin/importmap must not be restored"

    gemfile = Rails.root.join("Gemfile").read

    assert_match(/^\s*gem\s+["']importmap-rails["']/, gemfile)
  end

  # An Inertia shell owns the document and nothing else: the header, footer and preference controls
  # are the React surface layout's, and Turbo is never loaded there, so a Turbo refresh contract in
  # this layout would describe behaviour that cannot happen.
  test "every inertia layout is a document shell for its own surface entrypoint and no other" do
    INERTIA_LAYOUTS.each do |path, entrypoint|
      contents = Rails.root.join(path).read
      foreign = INERTIA_LAYOUTS.values - [entrypoint]

      assert_not_includes contents, "turbo-refresh-method",
                          "layout #{path} does not load Turbo, so it must not declare a Turbo refresh contract"
      assert_not_includes contents, "turbo-refresh-scroll",
                          "layout #{path} does not load Turbo, so it must not declare a Turbo refresh contract"
      # The head-level Turnstile API script is the one shared partial a shell still renders: the
      # challenge is drawn by React but its script has to be in the document first.
      chrome_partials = contents.scan(/render "layouts\/shared\/(\w+)"/).flatten - ["cloudflare_turnstile_api"]

      assert_empty chrome_partials,
                   "layout #{path} must leave header and footer chrome to the React surface layout"
      assert_includes contents, %(vite_typescript_tag "#{entrypoint}")
      # A stylesheet reached through the entrypoint's JavaScript is dropped by
      # `ViteRuby::Manifest#resolve_entries` while the dev server runs, so it cannot style the first
      # paint. The link has to be in the layout to block rendering in every environment.
      family, surface = path.delete_prefix("app/views/layouts/").split("/").first(2)

      assert_includes contents, %(vite_stylesheet_tag "~/styles/surfaces/#{family}_#{surface}.css"),
                      "layout #{path} must link its own surface stylesheet"
      assert_includes contents, "inertia_root", "layout #{path} must render the Inertia root element"
      assert_not_includes contents, "yield", "layout #{path} renders the page through Inertia, not a yield"

      foreign.each do |other|
        assert_not_includes contents, other, "layout #{path} must not load another surface's entrypoint"
      end
    end
  end
end
