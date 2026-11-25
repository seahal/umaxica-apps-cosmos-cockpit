# frozen_string_literal: true

class RpPasskeyEnrollmentAdmission < RpBaseAppRecord
  belongs_to :enrollment, class_name: "RpPasskeyEnrollment", inverse_of: :admission
end
