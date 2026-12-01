# typed: false
# frozen_string_literal: true

module Base
  module App
    class BrowsersController < ::Base::App::ApplicationController
      include ::BaseBrowserSettingsActions

      AUTHENTICATION_MODE = :open
    end
  end
end
