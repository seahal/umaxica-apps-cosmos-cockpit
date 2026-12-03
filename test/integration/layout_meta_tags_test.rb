# typed: false
# frozen_string_literal: true

require "test_helper"

class LayoutMetaTagsTest < ActiveSupport::TestCase
  INERTIA_LAYOUT_PATHS = {
    "Base::App::Inertia" => "app/views/layouts/base/app/inertia.html.erb",
    "Base::Com::Inertia" => "app/views/layouts/base/com/inertia.html.erb",
    "Base::Org::Inertia" => "app/views/layouts/base/org/inertia.html.erb",
    "Tech::Org::Inertia" => "app/views/layouts/tech/org/inertia.html.erb",
  }.freeze

  test "all layouts include a charset meta tag" do
    INERTIA_LAYOUT_PATHS.each do |name, path|
      content = Rails.root.join(path).read

      assert_includes content, '<meta charset="utf-8">', "Expected charset meta tag in #{name} layout (#{path})"
    end
  end

  test "all layouts include title tag" do
    INERTIA_LAYOUT_PATHS.each do |name, path|
      content = Rails.root.join(path).read

      assert_match(
        /display_meta_tags|<title>/, content,
        "Expected title tag in #{name} layout (#{path})",
      )
    end
  end

  test "inertia layouts include lang and theme markers" do
    INERTIA_LAYOUT_PATHS.each_value do |path|
      content = Rails.root.join(path).read

      assert_includes content, 'lang="<%= I18n.locale %>"'
      assert_match(/data-theme="<%= theme_cookie_value(?:\([^)]*\))? %>"/, content)
      assert_match(/class="<%= theme_html_class(?:\([^)]*\))? %>"/, content)
      assert_includes content, "page_title(inertia_page&.dig(:props, :title))"
    end
  end
end
