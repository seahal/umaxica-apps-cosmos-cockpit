# typed: false
# frozen_string_literal: true

module Base
  module Com
    module Guest
      class ExperiencesController < ::Base::Com::ApplicationController
        include ::BaseExperienceIndexActions
        include ::BaseExperienceAdmission

        AUTHENTICATION_MODE = :open

        EXPERIENCE_ADMISSION = :guest
      end
    end
  end
end
