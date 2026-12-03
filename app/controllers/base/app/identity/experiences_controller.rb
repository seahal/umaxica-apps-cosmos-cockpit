# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      class ExperiencesController < ::Base::App::ApplicationController
        include ::BaseExperienceIndexActions
        include ::BaseExperienceAdmission

        AUTHENTICATION_MODE = :private

        EXPERIENCE_ADMISSION = :identity

        declare_authentication_mode! :private
        before_action :authorize_account_experience
      end
    end
  end
end
