# typed: false
# frozen_string_literal: true

module Base
  module Org
    module Sign
      class CancellationsController < Base::Org::ApplicationController
        include ::OidcRpSignCancellation

        AUTHENTICATION_MODE = :open
        declare_authentication_mode! :open
      end
    end
  end
end
