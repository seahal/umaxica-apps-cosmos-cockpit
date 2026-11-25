# frozen_string_literal: true

class RpPasskeyEnrollmentTransition < RpBaseAppRecord
  belongs_to :enrollment, class_name: "RpPasskeyEnrollment", inverse_of: :transitions
end
