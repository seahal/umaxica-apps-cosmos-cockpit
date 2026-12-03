# frozen_string_literal: true

class ValidateFirstMethodPurpose < ActiveRecord::Migration[8.2]
  def change
    validate_check_constraint(:client_first_method_enrollments, name: "first_method_kind")
    validate_check_constraint(:client_first_method_enrollments, name: "first_method_purpose")
  end
end
