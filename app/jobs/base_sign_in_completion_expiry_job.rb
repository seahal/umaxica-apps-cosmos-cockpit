# typed: false
# frozen_string_literal: true

# The owner deadline refuses synchronously. A late scheduler only reconciles retained state.
class BaseSignInCompletionExpiryJob < ApplicationJob
  queue_as :retention

  MODELS = { app: BaseSignInCompletion, org: OrgBaseSignInCompletion }.freeze

  public

  def perform
    MODELS.each do |realm, model|
      model.connection_class_for_self.connected_to(role: :writing) do
        expired = model.where(state: %w(review selection activating), deadline_at: ..model.database_now)
        expired.in_batches(of: 200) do |batch|
          batch.pluck(:id).each do |completion_id|
            BaseSignInCompletionDispositionJob.perform_later(realm: realm.to_s, completion_id:)
          end
        end
      end
    end
  end
end
