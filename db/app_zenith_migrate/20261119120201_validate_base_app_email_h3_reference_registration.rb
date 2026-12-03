# frozen_string_literal: true

class ValidateBaseAppEmailH3ReferenceRegistration < ActiveRecord::Migration[8.2]
  def change
    validate_foreign_key(
      :base_app_email_h3_references, :client_registrations, name: "fk_base_app_email_h3_registration",
    )
  end
end
