# typed: false
# frozen_string_literal: true

module BasePendingSignInSelectionActions
  extend ActiveSupport::Concern

  private

  def pending_selection_keys
    keys = %i(persona_public_id organization_public_id organization_unit_public_id)
    keys.unshift(:avatar_public_id) if pending_sign_in_realm == :app
    keys
  end

  def pending_selection_fields(tuple)
    pending_selection_keys.zip(tuple).to_h
  end

  def pending_selection_options
    BaseSelectorAuthority.selection_options(surface: pending_sign_in_realm, principal: @pending_actor).fetch(:accounts)
      .map do |candidate|
        tuple = [
          candidate.fetch(:public_id),
          candidate.fetch(:organization).fetch(:public_id),
          candidate.fetch(:organization).fetch(:unit_public_id),
        ]
        tuple.unshift(candidate.fetch(:avatar).fetch(:public_id)) if pending_sign_in_realm == :app
        tuple
      end
  end

  def pending_selection_details(tuple)
    labels =
      if pending_sign_in_realm == :app
        [
          t("base.app.selectors.show.avatar_label"),
          t("base.app.selectors.show.account_label"),
          t("base.app.selectors.show.organization_label"),
          t("base.app.selectors.show.unit_label"),
        ]
      else
        [
          t("base.org.selectors.show.account_label"),
          t("base.org.selectors.show.organization_label"),
          t("base.org.selectors.show.unit_label"),
        ]
      end
    labels.zip(tuple).map! { |label, value| { label:, value: } }
  end

  def pending_bootstrap_eligible?
    return false unless pending_sign_in_realm == :app

    ClientRegistrationCompletion.exists?(client_id: @pending_actor.id)
  end
end
