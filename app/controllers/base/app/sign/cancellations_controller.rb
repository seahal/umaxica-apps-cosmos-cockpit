# typed: false
# frozen_string_literal: true

module Base
  module App
    module Sign
      class CancellationsController < Base::App::ApplicationController
        include ::OidcRpSignCancellation

        AUTHENTICATION_MODE = :open
        declare_authentication_mode! :open
      end
    end
  end
end
