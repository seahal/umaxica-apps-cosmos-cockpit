# typed: false
# frozen_string_literal: true

class ClientRegistrationExperienceOrigin < AppZenithRecord
  belongs_to :registration, class_name: "ClientRegistration"

  validates :experience_reference_digest, presence: true, length: { is: 32 }
  validates :host, presence: true, length: { maximum: 253 }

  public

  def readonly? = persisted?
end
