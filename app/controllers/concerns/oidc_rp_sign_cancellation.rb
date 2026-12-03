# typed: false
# frozen_string_literal: true

# A generic, read-only landing page when the user cancels sign-in on the RP.
module OidcRpSignCancellation
  extend ActiveSupport::Concern

  public

  def show
    response.set_header("Cache-Control", "no-store")
    render plain: t("oidc_rp.cancellation.body")
  end

  private

  def browser_rp_invalid_credentials_are_ignored?
    true
  end
end
