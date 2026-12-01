# typed: false
# frozen_string_literal: true

module Base
  module App
    module Api
      module V0
        module Guest
          module Experience
            class ThemesController < ::Base::App::ApplicationController
              include ::BaseExperienceJsonActions
              include ::BaseExperienceAdmission
              include ::BaseExperienceApi

              AUTHENTICATION_MODE = :open

              base_experience_api!
              EXPERIENCE_ADMISSION = :guest
            end
          end
        end
      end
    end
  end
end
