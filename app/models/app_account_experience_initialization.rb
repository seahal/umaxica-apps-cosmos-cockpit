# typed: false
# frozen_string_literal: true

class AppAccountExperienceInitialization < AppZenithRecord
  belongs_to :registration_completion, class_name: "ClientRegistrationCompletion"
  belongs_to :actor, class_name: "Client"

  validates :disposition, inclusion: { in: %w(applied skipped) }
  validates :recorded_at, presence: true

  public

  def readonly? = persisted?
end
