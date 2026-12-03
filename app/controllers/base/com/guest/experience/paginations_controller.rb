# typed: false
# frozen_string_literal: true

module Base
  module Com
    module Guest
      module Experience
        class PaginationsController < ::Base::Com::ApplicationController
          include ::BaseExperienceItemActions
          include ::BaseExperienceAdmission

          AUTHENTICATION_MODE = :open

          EXPERIENCE_ADMISSION = :guest
        end
      end
    end
  end
end
