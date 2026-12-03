# typed: false
# frozen_string_literal: true

module Base
  module App
    module Api
      module V0
        module Browser
          class ConsentsController < ::Base::App::ApplicationController
            include ::BaseConsentActions
            include ::BaseExperienceApi

            AUTHENTICATION_MODE = :open

            base_experience_api!
          end
        end
      end
    end
  end
end
