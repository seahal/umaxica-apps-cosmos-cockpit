# typed: false
# frozen_string_literal: true

module Base
  module App
    module Sign
      class EntriesController < Base::App::ApplicationController
        include ::BaseFapiSignEntry

        AUTHENTICATION_MODE = :open
        declare_authentication_mode! :open
        helper_method :neutral_sign_form_url, :neutral_sign_target_link_uri, :neutral_sign_cancel_path
      end
    end
  end
end
