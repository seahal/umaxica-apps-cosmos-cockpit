# typed: false
# frozen_string_literal: true

class AuthMethodGuard
  VERIFIED_EMAIL_STATUSES = [ClientEmailStatus::VERIFIED].freeze

  # Consolidation ADR 2.2: an ADVANCED actor keeps at least two active Passkeys; a deletion from two
  # to one is refused whatever authentication preceded it. Callers evaluate this under the owner lock.
  def self.can_remove_passkey?(actor, passkey, app_session: nil)
    return false if actor.security_mode_advanced? && active_passkeys_remaining(actor, passkey) < 2

    preserves_required_capabilities?(actor, passkey, for_app_passkey_removal: actor.is_a?(Client), app_session:)
  end
  public_class_method :can_remove_passkey?

  def self.active_passkeys_remaining(actor, passkey)
    surface = Webauthn::Surface.for({ Client => :app, Operator => :org }.fetch(actor.class))
    remaining = surface.passkey_class.where(
      surface.actor_foreign_key => actor.id,
      :status_id => surface.passkey_status_class::ACTIVE,
    ).where.not(id: passkey.id)
    remaining = remaining.where("discard_at > ?", ClientPasskey.database_now) if actor.is_a?(Client)
    remaining.count
  end

  private_class_method :active_passkeys_remaining

  def self.can_remove_email?(actor, email)
    preserves_required_capabilities?(actor, email)
  end
  public_class_method :can_remove_email?

  def self.can_remove_telephone?(actor, telephone)
    preserves_required_capabilities?(actor, telephone)
  end
  public_class_method :can_remove_telephone?

  def self.can_remove_totp?(actor, totp)
    preserves_required_capabilities?(actor, totp)
  end
  public_class_method :can_remove_totp?

  def self.can_remove_secret_credential?(actor, secret_credential)
    preserves_required_capabilities?(actor, secret_credential)
  end
  public_class_method :can_remove_secret_credential?

  def self.can_remove_external_identity?(actor, external_identity)
    # Removing a linked identity requires a usable alternative even when the linked
    # provider's current availability cannot be established by Governance.
    before = AuthenticationCredentialInventory.call(actor, reload: true)
    after = AuthenticationCredentialInventory.call(actor, excluding: external_identity, reload: true)

    after.has_usable_sign_in_capability? &&
      capability_survives?(before.has_usable_step_up_capability?, after.has_usable_step_up_capability?)
  end
  public_class_method :can_remove_external_identity?

  def self.preserves_required_capabilities?(actor, excluding, for_app_passkey_removal: false, app_session: nil)
    before = AuthenticationCredentialInventory.call(actor, reload: true, for_app_passkey_removal:, app_session:)
    after = AuthenticationCredentialInventory.call(
      actor, excluding:, reload: true, for_app_passkey_removal:, app_session:,
    )

    if actor.is_a?(Client) && actor.security_mode_normal? && !after.has_usable_sign_in_capability? &&
        (excluding.is_a?(ClientEmail) || excluding.is_a?(ClientTelephone) || excluding.is_a?(ClientPasskey))
      return false
    end

    capability_survives?(before.has_usable_sign_in_capability?, after.has_usable_sign_in_capability?) &&
      capability_survives?(before.has_usable_step_up_capability?, after.has_usable_step_up_capability?)
  end

  private_class_method :preserves_required_capabilities?

  def self.capability_survives?(was_available, remains_available)
    !was_available || remains_available
  end

  private_class_method :capability_survives?
end
