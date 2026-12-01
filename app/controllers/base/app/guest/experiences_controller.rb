# typed: false
# frozen_string_literal: true

module Base
  module App
    module Guest
      class ExperiencesController < ::Base::App::ApplicationController
        include ::BaseExperienceIndexActions
        include ::BaseExperienceAdmission

        AUTHENTICATION_MODE = :open

        EXPERIENCE_ADMISSION = :guest
      end
    end
  end
end
