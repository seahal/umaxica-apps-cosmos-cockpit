# typed: false
# frozen_string_literal: true

class OrgBaseSignInStaging < RpBaseOrgRecord
  self.table_name = "base_sign_in_staging"

  include ::BaseSignInStagingShape

  belongs_to :completion, class_name: "OrgBaseSignInCompletion", inverse_of: :staging

  validate :validate_staging_shapes
end
