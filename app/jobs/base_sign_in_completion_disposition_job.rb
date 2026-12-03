# typed: false
# frozen_string_literal: true

# Sends only a durable terminal fact to Visa. Repeating delivery cannot issue a session.
class BaseSignInCompletionDispositionJob < ApplicationJob
  queue_as :retention

  retry_on BaseFapiVisaClient::Unavailable, BaseFapiVisaClient::DeadlineExceeded,
           Oidc::AcmeServiceOrigin::ConfigurationUnavailable, wait: :polynomially_longer, attempts: 12

  public

  def perform(realm:, completion_id:)
    realm = realm.to_sym
    writer = BaseSignInCompletionWriter.new(realm:)
    model = BaseSignInCompletionWriter.model_for(realm)
    completion =
      model.connection_class_for_self.connected_to(role: :writing) do
        writer.expire!(completion: model.find(completion_id))
      end
    return unless %w(completed expired).include?(completion.state)

    BaseSignInDispositionOperation.call(realm:, completion:)
  end
end
