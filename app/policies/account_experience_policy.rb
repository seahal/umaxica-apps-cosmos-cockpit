# typed: false
# frozen_string_literal: true

class AccountExperiencePolicy < ApplicationPolicy
  public

  def show? = owner?

  def update? = owner?

  def destroy? = owner?
end
