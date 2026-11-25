# frozen_string_literal: true

module Exit
  module App
    class SessionsController < ApplicationController
      public

      def destroy
        exit_session.sign_out!
        clear_exit_cookie
        redirect_to(exit_app_root_path, status: :see_other)
      end
    end
  end
end
