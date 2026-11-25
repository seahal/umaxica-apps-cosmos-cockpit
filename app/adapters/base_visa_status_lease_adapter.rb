# typed: false
# frozen_string_literal: true

require "digest"

# Coordinates only the outgoing check. The Base writer remains the source of
# truth for the session deadline and revocation.
class BaseVisaStatusLeaseAdapter
  class Unavailable < StandardError; end

  LEASE_SECONDS = 10
  RELEASE_SCRIPT = <<~LUA.freeze
    if redis.call("GET", KEYS[1]) == ARGV[1] then
      return redis.call("DEL", KEYS[1])
    end
    return 0
  LUA
  private_constant :RELEASE_SCRIPT

  def initialize
    @connection = Umaxica::Valkey::Connection.new(
      namespace: Umaxica::Valkey::Namespaces.rp_refresh(**Umaxica::Valkey::Namespaces.runtime_scope),
    )
  rescue Umaxica::Valkey::Unavailable, Umaxica::Valkey::ConfigurationError => e
    raise Unavailable, "Visa session status coordination unavailable", cause: e
  end

  public

  # Retaining the lease coalesces repeated checks until its existing TTL elapses.
  def synchronize(cell:, session_id:, retain: false)
    digest = Digest::SHA256.hexdigest("#{cell}:#{session_id}")
    key = @connection.key("visa_status:#{digest}")
    token = SecureRandom.hex(32)
    acquired = @connection.call("SET", key, token, "NX", "EX", LEASE_SECONDS) == "OK"
    raise Unavailable, "Visa session status check already in progress" unless acquired

    yield
  rescue Umaxica::Valkey::Unavailable => e
    raise Unavailable, "Visa session status coordination unavailable", cause: e
  ensure
    release(key, token) if acquired && !retain
    @connection.close
  end

  private

  def release(key, token)
    @connection.call("EVAL", RELEASE_SCRIPT, 1, key, token)
  rescue Umaxica::Valkey::Unavailable
    Rails.logger.warn(JitLogEvent.format("visa.session_status.lease_release_failed"))
  end
end
