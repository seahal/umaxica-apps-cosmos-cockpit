# typed: false
# frozen_string_literal: true

module Base
  module Org
    module Sign
      module In
        class ReviewsController < ::Base::Org::ApplicationController
          include ::BasePendingSignInAdmission
          include ::BasePendingSignInReviewActions

          AUTHENTICATION_MODE = :open
          declare_authentication_mode! :open

          before_action :require_pending_sign_in, if: :pending_sign_in_read?
        end
      end
    end
  end
end
