# typed: false
# frozen_string_literal: true

class AvatarGroupPolicy < ApplicationPolicy
  public
  def index?
    selected_owner_permission?("avatar.group.manage")
  end

  def index_organization?
    organization_groups_allowed?(record)
  end

  def show?
    same_selected_account? && owner_permission?(record, "avatar.group.manage")
  end

  def create?
    selected_owner_permission?("avatar.group.manage")
  end

  def update?
    same_selected_account? && record.active? && owner_permission?(record, "avatar.group.manage")
  end

  def destroy?
    same_selected_account? && record.active? && owner_permission?(record, "avatar.group.manage")
  end

  relation_scope do |relation|
    next relation.none unless index?

    groups_owned_by(relation, Actor.selection.collective_public_id)
  end

  relation_scope :organization do |relation, organization:|
    next relation.none unless organization_groups_allowed?(organization)

    groups_owned_by(relation, organization.public_id)
  end

  private

  def organization_groups_allowed?(organization)
    organization.is_a?(Enterprise) && group_surface == "app" && permission_for(
      surface: "app", collective_public_id: organization.public_id, permission: "avatar.group.manage",
    )
  end

  def groups_owned_by(relation, collective_public_id)
    surface = group_surface
    owner_group_ids = AvatarGroupOwnershipPeriodSource.current
      .where(owner_surface: surface, owner_collective_public_id: collective_public_id)
      .select(:avatar_group_id)

    relation.where(
      account_surface: surface,
      account_public_id: Actor.selection.account_public_id,
      id: owner_group_ids,
    )
  end

  def same_selected_account?
    surface = group_surface
    selection = Actor.selection
    record.is_a?(AvatarGroup) &&
      record.account_surface == surface &&
      record.account_public_id == selection.account_public_id
  end

  def selected_owner_permission?(permission)
    selection = Actor.selection
    return false unless selection.account_public_id.present? && selection.collective_public_id.present?

    permission_for(surface: group_surface, collective_public_id: selection.collective_public_id, permission: permission)
  end

  def owner_permission?(group, permission)
    return false unless group.is_a?(AvatarGroup)

    owner = group.current_ownership_period
    return false unless owner && owner.owner_surface == group_surface

    permission_for(
      surface: owner.owner_surface,
      collective_public_id: owner.owner_collective_public_id,
      permission: permission,
    )
  end

  def permission_for(surface:, collective_public_id:, permission:)
    surface = surface.to_s
    return false unless %w(app org).include?(surface)

    AvatarPermissionResolver.call(
      actor: user,
      surface: surface,
      subject_public_id: Actor.selection.account_public_id,
      owner_collective_public_id: collective_public_id,
      permission: permission,
    )
  end

  def group_surface
    surface = Actor.tld&.to_s
    return surface if surface == "app" && user.is_a?(Client)
    return surface if surface == "org" && user.is_a?(Operator)

    nil
  end
end
