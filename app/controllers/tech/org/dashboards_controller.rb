# typed: false
# frozen_string_literal: true

module Tech
  module Org
    class DashboardsController < Tech::Org::ApplicationController
      AUTHENTICATION_MODE = :private
      declare_authentication_mode! :private
      before_action :authenticate_browser_rp!

      public

      def show
        render inertia: true, props: {
          title: t("tech.org.dashboard.title"),
          heading: t("tech.org.dashboard.heading"),
          description: t("tech.org.dashboard.description"),
          tools_heading: t("tech.org.dashboard.tools_heading"),
          empty_state: t("tech.org.dashboard.empty_state"),
        }
      end
    end
  end
end
