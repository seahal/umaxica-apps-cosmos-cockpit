# typed: false
# frozen_string_literal: true

# Declarative step-up requirement DSL.
#
# `step_up` registers a before_action that calls the existing
# VerificationBase#require_step_up! / #require_step_up_unless_bootstrap!
# helpers. It lets a sensitive controller declare its step-up requirement in
# one line instead of hand-written hooks, reducing the risk that a new
# sensitive action silently ships without a step-up gate. The runtime
# behaviour (redirect/status) is identical to calling the underlying
# helper directly -- this concern only moves the declaration, not the logic.
module VerificationStepUpGuard
  extend ActiveSupport::Concern

  DECLARATIONS = Concurrent::Map.new
  private_constant :DECLARATIONS

  class_methods do
    # only:         actions the requirement applies to (forwarded to before_action only:)
    # scope:        step-up scope; defaults to the controller's #verification_scope
    #               so the scope stays single-sourced with the existing override.
    # bootstrap:    when true, uses require_step_up_unless_bootstrap! so actors with
    #               no step-up method configured are not blocked from setup.
    # at:           use :action when authorization or target validation must run first.
    def step_up(only:, scope: nil, bootstrap: false, at: :before_action, **policy)
      raise ArgumentError, "Invalid Step-Up enforcement point" unless %i(before_action action).include?(at)

      declarations = Array(only).index_with { { scope:, bootstrap:, policy: policy.freeze }.freeze }.stringify_keys
      existing = DECLARATIONS.fetch(self, {})
      raise ArgumentError, "Duplicate Step-Up declaration" if existing.keys.intersect?(declarations.keys)

      DECLARATIONS[self] = existing.merge(declarations).freeze
      return unless at == :before_action

      before_action(only:) do
        enforce_declared_step_up(scope:, bootstrap:, policy:)
      end
    end

    def step_up_declarations
      inherited = superclass.try(:step_up_declarations) || {}
      inherited.merge(DECLARATIONS.fetch(self, {})).freeze
    end
  end

  private

  def declared_step_up_scope = self.class.step_up_declarations.fetch(action_name).fetch(:scope)

  def require_declared_step_up!(scope: nil)
    declaration = self.class.step_up_declarations.fetch(action_name)
    enforce_declared_step_up(**declaration.merge(scope: scope || declaration.fetch(:scope)))
  end

  def enforce_declared_step_up(scope:, bootstrap:, policy:)
    options = { scope: scope || verification_scope, **policy }
    if bootstrap
      require_step_up_unless_bootstrap!(**options)
    else
      require_step_up!(**options)
    end
  end
end
