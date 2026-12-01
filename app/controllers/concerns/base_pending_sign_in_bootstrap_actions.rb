# typed: false
# frozen_string_literal: true

module BasePendingSignInBootstrapActions
  extend ActiveSupport::Concern
  include BasePendingSignInSelectionActions

  public

  def create
    unless @pending_completion.state == "selection" && @pending_completion.revision == pending_revision &&
        pending_bootstrap_eligible? && pending_selection_options.empty?
      return render_pending_sign_in_unavailable(:conflict)
    end

    @pending_actor.class.connection_class_for_self.connected_to(role: :writing) do
      @pending_actor.with_lock do
        pending_sign_in_writer.provision_selection!(completion: @pending_completion, revision: pending_revision) do
          BaseSelectorBootstrapAuthority.call(surface: pending_sign_in_realm, principal: @pending_actor)
        end
      end
    end
    redirect_to(pending_sign_in_path(:selection), status: :see_other)
  rescue BaseSignInCompletionWriter::InvalidTransition
    render_pending_sign_in_unavailable(:conflict)
  end
end
