# frozen_string_literal: true

class RpSocialLinkTransition < RpBaseAppRecord
  belongs_to :attempt, class_name: "RpSocialLinkAttempt", inverse_of: :transitions

  validates :reason, :occurred_at, presence: true

  public

  def readonly? = persisted?
end
