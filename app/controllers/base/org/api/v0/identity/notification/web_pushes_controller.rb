# typed: false
# frozen_string_literal: true

module Base
  module Org
    module Api
      module V0
        module Identity
          module Notification
            class WebPushesController < ::Base::Org::ApplicationController
              include ::BaseNotificationActions
              include ::BaseExperienceAdmission
              include ::BaseExperienceApi

              AUTHENTICATION_MODE = :private

              base_experience_api!
              EXPERIENCE_ADMISSION = :identity

              declare_authentication_mode! :private
              before_action :authorize_account_experience
            end
          end
        end
      end
    end
  end
end
