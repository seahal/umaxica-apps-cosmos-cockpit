# typed: false
# frozen_string_literal: true

# A generic, read-only page for expected abnormal OIDC endings. It never displays server reason data.
# Required private hooks: rp_sign_path(**options) and rp_root_path(**options), supplied by the including controller.
module OidcRpSignInterruption
  extend ActiveSupport::Concern

  public

  def show
    response.set_header("Cache-Control", "no-store")
    render template: "shared/oidc_rp_sign_interruptions/show", layout: "standalone_ceremony"
  end

  private

  # D-151 target carried from the failed start or callback; validated again because it arrives as a
  # query parameter. Retrying keeps it, and the way back uses it before falling back to the RP top.
  def interruption_target_link_uri
    RpTargetLinkUri.normalize(params[:target_link_uri])
  end

  def interruption_top_path
    interruption_target_link_uri || rp_root_path(ri: interruption_region)
  end

  def interruption_sign_path
    rp_sign_path(ri: interruption_region, target_link_uri: interruption_target_link_uri)
  end

  def interruption_region
    RequestContextContract.normalize_region(params[:ri])
  end

  def browser_rp_invalid_credentials_are_ignored?
    true
  end
end
