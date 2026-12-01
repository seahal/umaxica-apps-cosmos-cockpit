# typed: false
# frozen_string_literal: true

module Base
  module Com
    module Browser
      class ConsentsController < ::Base::Com::ApplicationController
        include ::BaseConsentActions

        AUTHENTICATION_MODE = :open
      end
    end
  end
end
