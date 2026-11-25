# typed: false
# frozen_string_literal: true

# Parse the raw header so duplicate names cannot be hidden by Rack's cookie parser.
module BaseFapiSlotCookieValue
  NAME = "__Host-rp_login_slot"

  class Invalid < StandardError; end

  module_function

  def read(header)
    values =
      header.to_s.split(";").filter_map do |pair|
        name, value = pair.strip.split("=", 2)
        (value || "") if name == NAME
      end
    raise Invalid if values.length > 1
    return nil if values.empty?

    RpLoginAttempt.handle_digest!(values.first)
    values.first
  rescue RpLoginAttempt::InvalidHandle
    raise Invalid
  end
end
