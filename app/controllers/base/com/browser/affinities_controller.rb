# typed: false
# frozen_string_literal: true

module Base
  module Com
    module Browser
      class AffinitiesController < ::Base::Com::ApplicationController
        include ::BaseAffinityActions

        AUTHENTICATION_MODE = :open
      end
    end
  end
end
