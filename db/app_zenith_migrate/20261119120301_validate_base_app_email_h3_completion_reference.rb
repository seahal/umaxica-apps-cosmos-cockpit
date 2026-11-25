# frozen_string_literal: true

class ValidateBaseAppEmailH3CompletionReference < ActiveRecord::Migration[8.2]
  def change
    validate_foreign_key(
      :base_app_email_h3_completions, :base_app_email_h3_references, name: "fk_base_app_email_h3_completion_reference",
    )
  end
end
