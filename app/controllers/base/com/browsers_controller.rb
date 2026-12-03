# typed: false
# frozen_string_literal: true

module Base
  module Com
    class BrowsersController < ::Base::Com::ApplicationController
      include ::BaseBrowserSettingsActions

      AUTHENTICATION_MODE = :open
    end
  end
end
