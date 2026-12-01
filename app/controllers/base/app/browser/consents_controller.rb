# typed: false
# frozen_string_literal: true

module Base
  module App
    module Browser
      class ConsentsController < ::Base::App::ApplicationController
        include ::BaseConsentActions

        AUTHENTICATION_MODE = :open
      end
    end
  end
end
