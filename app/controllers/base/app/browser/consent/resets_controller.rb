# typed: false
# frozen_string_literal: true

module Base
  module App
    module Browser
      module Consent
        class ResetsController < ::Base::App::ApplicationController
          include ::BaseConsentResetActions

          AUTHENTICATION_MODE = :open
        end
      end
    end
  end
end
