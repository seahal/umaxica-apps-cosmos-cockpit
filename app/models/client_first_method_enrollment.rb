# frozen_string_literal: true

class ClientFirstMethodEnrollment < AppZenithRecord
  belongs_to :client

  encrypts :payload
  attr_readonly :client_id, :method_name, :purpose, :public_id, :rp_session_ref, :browser_digest,
                :attempt_digest, :result_digest, :expires_at

  public

  def admit!(ceremony)
    return JSON.parse(payload).fetch("ceremony") == ceremony if %w(admitted proved).include?(state)
    return false unless state == "issued"

    update!(state: "admitted", payload: JSON.generate(ceremony:))
  end

  def prove!(ceremony, candidate)
    return false unless %w(admitted proved).include?(state)

    fields = JSON.parse(payload)
    return false unless fields.fetch("ceremony") == ceremony
    return fields.fetch("candidate") == candidate if state == "proved"

    update!(state: "proved", payload: JSON.generate(fields.merge("candidate" => candidate)))
  end

  def complete!(credential_ref)
    raise ArgumentError, "First-method proof required" unless state == "proved"

    update!(state: "completed", payload: JSON.generate(credential_ref:))
  end
end
