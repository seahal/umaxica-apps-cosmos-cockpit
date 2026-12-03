# typed: false
# frozen_string_literal: true

# Reports a terminal fact from the realm-local writer. The browser delivery URL
# is reconstructed from the pinned Visa origin and the closed delivery route.
class BaseSignInDispositionOperation
  Result = Data.define(:outcome, :delivery_url)
  DELIVERY_PATH = %r{\A/sign/in/session_delivery\?reference=[A-Za-z0-9_-]{43}\z}

  def self.call(realm:, completion:)
    new(realm:).call(completion:)
  end
  public_class_method :call

  def initialize(realm:)
    @realm = realm
    @model = BaseSignInCompletionWriter.model_for(realm)
  end

  public

  def call(completion:)
    raise ArgumentError, "incorrect Base completion owner" unless completion.instance_of?(@model)

    stored =
      @model.connection_class_for_self.connected_to(role: :writing) do
        @model.preload(:login_attempt, :receipt).find(completion.id)
      end
    outcome = verified_outcome(stored)
    attempt = stored.login_attempt
    origin = trusted_origin
    unless attempt.issuer == origin.origin
      raise BaseSignInCompletionWriter::InvalidTransition, "Base completion was issued by an unexpected Visa origin"
    end

    sender = BaseFapiVisaClient::Sender.new(version: attempt.sender_key_version, thumbprint: attempt.dpop_jkt)
    decision = BaseFapiVisaClient.new(origin:, realm: @realm).report_reservation_disposition(
      reservation: stored.reservation_public_id, completion: stored.public_id, base_outcome: outcome,
      receipt: stored.public_id, sender:,
    )
    Result.new(outcome:, delivery_url: delivery_url(decision, outcome:, origin:))
  end

  private

  def verified_outcome(completion)
    committed = completion.state == "completed"
    unless %w(completed expired).include?(completion.state) && committed == completion.receipt.present?
      raise BaseSignInCompletionWriter::InvalidTransition, "Base completion disposition disagrees with its receipt"
    end

    committed ? "committed" : "expired"
  end

  def trusted_origin
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    host =
      case @realm
      when :app then hosts.visa_service.host
      when :org then hosts.visa_staff.host
      end
    Oidc::AcmeServiceOrigin.from_configured_host(host, default_scheme: "https")
  end

  def delivery_url(decision, outcome:, origin:)
    unless decision.is_a?(Hash) && decision["outcome"] == outcome
      raise BaseFapiVisaClient::ExchangeFailed, "Visa returned an invalid Base disposition decision"
    end
    return unless decision.key?("delivery")

    path = decision.fetch("delivery")
    unless outcome == "committed" && path.is_a?(String) && DELIVERY_PATH.match?(path)
      raise BaseFapiVisaClient::ExchangeFailed, "Visa returned an invalid browser delivery locator"
    end

    "#{origin.origin}#{path}"
  end
end
