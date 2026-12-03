# typed: false
# frozen_string_literal: true

class Actor
  class SelectedContext
    attr_reader :persona_public_id, :collective_public_id, :collective_unit_public_id,
                :avatar_public_id, :selected_at

    def initialize(persona_public_id: nil, collective_public_id: nil, collective_unit_public_id: nil,
                   avatar_public_id: nil, selected_at: nil)
      @persona_public_id = persona_public_id
      @collective_public_id = collective_public_id
      @collective_unit_public_id = collective_unit_public_id
      @avatar_public_id = avatar_public_id
      @selected_at = selected_at
      freeze
    end

    public

    def persona_selected?
      persona_public_id.present?
    end

    def organization_context_selected?
      persona_selected? && collective_public_id.present? && collective_unit_public_id.present?
    end

    def selected?
      organization_context_selected?
    end

    def ==(other)
      other.is_a?(self.class) &&
        persona_public_id == other.persona_public_id &&
        collective_public_id == other.collective_public_id &&
        collective_unit_public_id == other.collective_unit_public_id &&
        avatar_public_id == other.avatar_public_id &&
        selected_at == other.selected_at
    end

    alias eql? ==

    def hash
      [
        self.class,
        persona_public_id,
        collective_public_id,
        collective_unit_public_id,
        avatar_public_id,
        selected_at,
      ].hash
    end

    NULL = new.freeze
  end
end
