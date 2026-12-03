# frozen_string_literal: true

# Distinguishes first Step-Up method bootstrap from a later registration after Step-Up: an
# additional TOTP, or a replacement email or telephone (specs/base-app-totp-management/spec.md).
# Existing rows are first-method attempts. Telephone is accepted only as an addition.
class AddPurposeToClientFirstMethodEnrollments < ActiveRecord::Migration[8.2]
  def change
    add_column(:client_first_method_enrollments, :purpose, :string, null: false, default: "first_method")
    change_column_default(:client_first_method_enrollments, :purpose, from: "first_method", to: nil)
    remove_check_constraint(
      :client_first_method_enrollments, "method_name IN ('email', 'totp')", name: "first_method_kind",
    )
    add_check_constraint(
      :client_first_method_enrollments,
      "method_name IN ('email', 'totp', 'telephone')",
      name: "first_method_kind", validate: false,
    )
    add_check_constraint(
      :client_first_method_enrollments,
      "(purpose = 'first_method' AND method_name IN ('email', 'totp')) OR " \
      "(purpose = 'addition' AND method_name IN ('email', 'totp', 'telephone'))",
      name: "first_method_purpose", validate: false,
    )
  end
end
