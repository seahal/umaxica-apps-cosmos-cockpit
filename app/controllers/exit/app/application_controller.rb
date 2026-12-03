# frozen_string_literal: true

module Exit
  module App
    class ApplicationController < Exit::ApplicationController
      before_action :require_exit_session!

      rescue_from ActiveRecord::RecordNotFound, with: :render_exit_unavailable
      rescue_from ClientExitSession::Unavailable, with: :render_exit_unavailable

      private

      attr_reader :exit_session

      def require_exit_session!
        @exit_session = ClientExitSession.authenticate(token: cookies[exit_cookie_name])
        return if exit_session

        clear_exit_cookie
        render_exit_unavailable
      end

      def clear_exit_cookie
        cookies.delete(exit_cookie_name, path: "/", secure: secure_exit_cookie?) if cookies[exit_cookie_name]
      end

      def exit_cookie_name
        secure_exit_cookie? ? "__Host-exit-app" : "exit-app"
      end

      def secure_exit_cookie?
        JitSessionCookieConfig.force_secure?
      end

      def render_exit_unavailable
        head :not_found
      end
    end
  end
end
