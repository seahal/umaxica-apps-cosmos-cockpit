# typed: false
# frozen_string_literal: true

module Base
  module Org
    module Api
      module V0
        module Browser
          class ConsentsController < ::Base::Org::ApplicationController
            include ::BaseConsentActions
            include ::BaseExperienceApi

            AUTHENTICATION_MODE = :open

            skip_before_action :enforce_second_passkey_gate!

            base_experience_api!
          end
        end
      end
    end
  end
end
