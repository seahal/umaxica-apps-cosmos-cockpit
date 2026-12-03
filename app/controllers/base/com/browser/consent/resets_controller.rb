# typed: false
# frozen_string_literal: true

module Base
  module Com
    module Browser
      module Consent
        class ResetsController < ::Base::Com::ApplicationController
          include ::BaseConsentResetActions

          AUTHENTICATION_MODE = :open
        end
      end
    end
  end
end
