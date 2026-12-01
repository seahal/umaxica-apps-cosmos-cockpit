# typed: false
# frozen_string_literal: true

module Base
  module App
    class GuestsController < ::Base::App::ApplicationController
      include ::SurfaceInertiaPage
      include ::BaseExperienceAdmission

      AUTHENTICATION_MODE = :open
      EXPERIENCE_ADMISSION = :guest

      public

      def show
        title = t("base.app.guest.title")
        render inertia: true, props: {
          title: title,
          heading: title,
          links: [
            {
              label: t("base.experience_cutover.browser_experience"),
              href: base_app_guest_experience_path(ri: params[:ri]),
            },
          ],
        }
      end
    end
  end
end
