# frozen_string_literal: true

class RpPasskeyEnrollmentCandidate < RpBaseAppRecord
  belongs_to :enrollment, class_name: "RpPasskeyEnrollment", inverse_of: :candidate
end
