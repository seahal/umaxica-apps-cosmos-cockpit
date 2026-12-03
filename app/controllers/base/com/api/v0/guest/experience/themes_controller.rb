# typed: false
# frozen_string_literal: true

module Base
  module Com
    module Api
      module V0
        module Guest
          module Experience
            class ThemesController < ::Base::Com::ApplicationController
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
