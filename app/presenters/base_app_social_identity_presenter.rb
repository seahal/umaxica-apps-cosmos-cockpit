# frozen_string_literal: true

class BaseAppSocialIdentityPresenter
  def initialize(client)
    @states = client.client_external_identities.effective_binding.pluck(:provider, :state).to_h
  end

  public

  def unreleased?(provider)
    @states.key?(provider)
  end

  def summary(provider)
    {
      name: provider.capitalize,
      status_label: status_label(provider),
    }
  end

  private

  def status_label(provider)
    case @states[provider]
    when nil
      I18n.t("base.shared.identity.social_identities.unlinked")
    when "active"
      I18n.t("base.shared.identity.social_identities.linked")
    else
      I18n.t("base.shared.identity.social_identities.provider_revoked")
    end
  end
end
