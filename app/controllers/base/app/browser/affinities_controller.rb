# typed: false
# frozen_string_literal: true

module Base
  module App
    module Browser
      class AffinitiesController < ::Base::App::ApplicationController
        include ::BaseAffinityActions

        AUTHENTICATION_MODE = :open
      end
    end
  end
end
