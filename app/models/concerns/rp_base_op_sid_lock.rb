# typed: false
# frozen_string_literal: true

module RpBaseOpSidLock
  extend ActiveSupport::Concern

  class_methods do
    def lock_sid!(issuer:, sid:)
      connection = lease_connection
      raise ArgumentError, "SID lock requires a writer transaction" unless connection.transaction_open?

      key = Digest::SHA256.digest(JSON.generate(["rp-op-sid", issuer, self::REALM, self::CLIENT_ID, sid])).unpack1("q>")
      connection.execute("SELECT pg_advisory_xact_lock(#{connection.quote(key)})")
    end
  end
end
