# frozen_string_literal: true

class SecretManagementIntentValue < Data.define(:action, :target_ref)
  ACTIONS = %w(reserve present confirm cancel reattempt rename revoke).freeze
  PUBLIC_REF = /\A[A-Za-z0-9_-]{21}\z/
  OPERATION_REF = /\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/

  def initialize(action:, target_ref:)
    format = (action == "reserve") ? OPERATION_REF : PUBLIC_REF
    unless ACTIONS.include?(action) && target_ref.is_a?(String) && format.match?(target_ref)
      raise ArgumentError, "invalid Secret management intent"
    end

    super(action: action.dup.freeze, target_ref: target_ref.dup.freeze)
  end
end
