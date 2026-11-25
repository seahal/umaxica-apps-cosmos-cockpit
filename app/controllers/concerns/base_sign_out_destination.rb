# typed: false
# frozen_string_literal: true

module BaseSignOutDestination
  extend ActiveSupport::Concern

  # Required private hooks: rp_session_class, rp_root_path(**options), rp_sign_out_path(**options),
  # rp_sign_out_completed_description and
  # rp_sign_out_unavailable_after_local_description.

  private

  def render_sign_out_page(page, status: :ok)
    render template: "shared/rp_sign_outs/show", layout: "standalone_ceremony", locals: page, status:
  end

  def render_oidc_rp_logout_completion
    clear_browser_site_data!
    render_sign_out_page(
      {
        title: t("sign.shared.sign_out.completed_title"),
        description: rp_sign_out_completed_description,
        form: nil,
        home_link: sign_out_home_link,
      },
    )
  end

  def render_oidc_rp_logout_unavailable(after_local_commit:, plain: false)
    clear_browser_site_data! if after_local_commit
    return render plain: t("oidc_rp.retry_later"), status: :service_unavailable if plain

    description =
      after_local_commit ? rp_sign_out_unavailable_after_local_description :
           t("sign.shared.sign_out.unavailable_description")
    render_sign_out_page(
      {
        title: t("sign.shared.sign_out.unavailable_title"),
        description:,
        form: nil,
        home_link: sign_out_home_link,
      },
      status: :service_unavailable,
    )
  end

  # Once the local session is gone, signed-in documents must not come back through Back. "cache"
  # evicts HTTP and back/forward cache entries; "storage" drops origin storage, including the key
  # that encrypts Inertia history state. Cookies are left to the explicit credential clearing.
  def clear_browser_site_data!
    response.set_header("Clear-Site-Data", '"cache", "storage"')
  end

  def sign_out_home_link
    { label: t("sign.shared.sign_out.home_link"), href: rp_root_path(ri: sign_out_region) }
  end

  def sign_out_region
    RequestContextContract.normalize_region(params[:ri])
  end
end
