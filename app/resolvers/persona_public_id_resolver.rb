# typed: false
# frozen_string_literal: true

# Normalize legacy selection requests at the input boundary during the Persona key cutover.
class PersonaPublicIdResolver
  public

  def self.call(fields)
    current = fields[:persona_public_id]
    legacy = fields[:account_public_id]
    if (fields.key?(:persona_public_id) && !current.is_a?(String)) ||
        (fields.key?(:account_public_id) && !legacy.is_a?(String)) ||
        (fields.key?(:persona_public_id) && fields.key?(:account_public_id) && current != legacy)
      raise ActionController::BadRequest, "invalid persona public ID"
    end

    fields.key?(:persona_public_id) ? current : legacy
  end
  public_class_method :call
end
