# typed: false
# frozen_string_literal: true

module Base
  module Org
    class BrowsersController < ::Base::Org::ApplicationController
      include ::BaseBrowserSettingsActions

      AUTHENTICATION_MODE = :open

      skip_before_action :enforce_second_passkey_gate!
    end
  end
end
