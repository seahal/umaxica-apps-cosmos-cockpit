# typed: false
# frozen_string_literal: true

class BaseSignInStaging < RpBaseAppRecord
  self.table_name = "base_sign_in_staging"

  include ::BaseSignInStagingShape

  belongs_to :completion, class_name: "BaseSignInCompletion", inverse_of: :staging

  validate :validate_staging_shapes
end
