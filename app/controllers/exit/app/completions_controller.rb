# frozen_string_literal: true

module Exit
  module App
    class CompletionsController < Exit::ApplicationController
      public

      def show
        origin = Rails.configuration.x.boot_config.fetch(:hosts).base_service
        render locals: { sign_in_url: "#{origin}#{base_app_sign_show_path}" }
      end
    end
  end
end
