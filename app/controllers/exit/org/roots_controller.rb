# frozen_string_literal: true

module Exit
  module Org
    class RootsController < Exit::ApplicationController
      public

      def show
        render "exit/shared/unavailable", status: :service_unavailable
      end
    end
  end
end
