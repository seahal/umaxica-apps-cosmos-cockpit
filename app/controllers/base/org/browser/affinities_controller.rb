# typed: false
# frozen_string_literal: true

module Base
  module Org
    module Browser
      class AffinitiesController < ::Base::Org::ApplicationController
        include ::BaseAffinityActions

        AUTHENTICATION_MODE = :open

        skip_before_action :enforce_second_passkey_gate!
      end
    end
  end
end
