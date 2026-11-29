# typed: false
# frozen_string_literal: true

module Base
  module App
    class SessionsController < Base::App::ApplicationController
      AUTHENTICATION_MODE = :private
      declare_authentication_mode! :private

      public

      def index
        authorize!(current_client, to: :show?)
        render layout: "standalone_ceremony"
      end
    end
  end
end
