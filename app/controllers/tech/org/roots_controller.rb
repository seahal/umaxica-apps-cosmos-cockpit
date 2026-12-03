# typed: false
# frozen_string_literal: true

module Tech
  module Org
    class RootsController < Tech::Org::ApplicationController
      AUTHENTICATION_MODE = :bare

      public

      def index
        render inertia: true, props: {
          title: t("tech.org.roots.title"),
          heading: t("tech.org.roots.heading"),
          description: t("tech.org.roots.description"),
        }
      end
    end
  end
end
