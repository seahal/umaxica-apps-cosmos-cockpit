# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      module Experience
        class PaginationsController < ::Base::App::ApplicationController
          include ::BaseExperienceItemActions
          include ::BaseExperienceAdmission

          AUTHENTICATION_MODE = :private

          EXPERIENCE_ADMISSION = :identity

          declare_authentication_mode! :private
          before_action :authorize_account_experience
        end
      end
    end
  end
end
