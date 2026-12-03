# typed: false
# frozen_string_literal: true

module OidcRpSessionCookie
  extend ActiveSupport::Concern

  SESSION_RENEWAL_COOKIE_GRACE = 5.minutes

  private

  def install_authenticated_session!(rp_session)
    reset_session
    session[:inertia_clear_history] = true
    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] =
      OidcRpBrowserCredentialContract.session_cookie_options(
        expires_at: rp_session.absolute_expires_at + SESSION_RENEWAL_COOKIE_GRACE,
      ).merge(value: rp_session.public_id)
    delete_browser_access_cookies!
  end

  def delete_browser_access_cookies!
    cookies.delete(
      OidcRpBrowserCredentialContract::ACCESS_COOKIE,
      OidcRpBrowserCredentialContract.access_cookie_deletion_options,
    )
    cookies.delete(
      OidcRpBrowserCredentialContract::REFRESH_COOKIE,
      OidcRpBrowserCredentialContract.refresh_cookie_deletion_options,
    )
  end
end
