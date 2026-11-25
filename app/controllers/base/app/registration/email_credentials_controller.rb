# typed: false
# frozen_string_literal: true

module Base
  module App
    module Registration
      # Retired email H3 endpoint. Email registration finishes at H1.
      class EmailCredentialsController < Base::App::BareController
        AUTHENTICATION_MODE = :bare

        skip_forgery_protection only: :create

        public

        def create
          response.set_header("Cache-Control", "no-store")
          response.set_header("Referrer-Policy", "no-referrer")
          head :gone
        end
      end
    end
  end
end
