# frozen_string_literal: true

class RpSocialLinkCandidate < RpBaseAppRecord
  belongs_to :attempt, class_name: "RpSocialLinkAttempt", inverse_of: :candidate

  encrypts :subject

  validates :issuer, :subject, :audience, presence: true
  validates :candidate_digest, :result_ref_digest, length: { is: 32 }

  public

  def readonly? = persisted?
end
