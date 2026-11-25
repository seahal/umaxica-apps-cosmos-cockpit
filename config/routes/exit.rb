# typed: false
# frozen_string_literal: true

namespace :exit, path: "" do
  constraints(
    host: [Rails.configuration.x.boot_config.fetch(:hosts).exit_service.host, ENV["PRIVATE_EXIT_SERVICE_URL"],
           "exit.app.localhost",].compact,
  ) do
    namespace :app, path: "" do
      root "roots#show"
      resource :session, only: :destroy
      resource :withdrawal, only: :show
      resource :recovery, only: %i(show create)
      resource :termination, only: %i(show create)
      resource :completion, only: :show
      resources :exports, only: %i(create show), param: :public_id
    end
  end

  constraints(
    host: [Rails.configuration.x.boot_config.fetch(:hosts).exit_staff.host, ENV["PRIVATE_EXIT_STAFF_URL"],
           "exit.org.localhost",].compact,
  ) do
    namespace :org, path: "" do
      root "roots#show"
    end
  end
end
