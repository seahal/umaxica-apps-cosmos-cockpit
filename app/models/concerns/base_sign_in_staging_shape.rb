# typed: false
# frozen_string_literal: true

module BaseSignInStagingShape
  private

  def validate_staging_shapes
    errors.add(:review_values, :invalid) unless review_values.is_a?(Hash)
    errors.add(:selection, :invalid) unless selection.is_a?(Array)
  end
end
