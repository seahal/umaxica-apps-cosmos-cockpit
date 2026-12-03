# typed: false
# frozen_string_literal: true

require "digest"
require "base64"

# One durable Base FAPI login admission. The opaque state and slot secrets are stored only as
# SHA-256 digests; the PKCE verifier is encrypted at rest and never included in logs or URLs.
module RpLoginAttemptPersistence
  extend ActiveSupport::Concern

  STATUSES = %w(pending exchanging completed cancelled expired failed).freeze
  ACTIVE_STATUSES = %w(pending exchanging).freeze
  TRANSITIONS = {
    "pending" => %w(exchanging cancelled expired failed).freeze,
    "exchanging" => %w(completed cancelled expired failed).freeze,
  }.freeze
  HANDLE_PATTERN = /\A[A-Za-z0-9_-]{43}\z/

  class InvalidHandle < StandardError; end

  def self.model_for(realm)
    case realm
    when :app then RpLoginAttempt
    when :org then RpBaseOrgLoginAttempt
    else raise ArgumentError, "Unknown Base FAPI realm"
    end
  end
  public_class_method :model_for

  class_methods do
    def configure_login_attempt_persistence
      encrypts(:verifier)

      validates :handle_digest, :state_digest, presence: true
      validates :handle_digest, :state_digest, length: { is: 32 }
      validates :client_id, :issuer, :nonce, :verifier, :sender_key_version, :dpop_jkt, :return_path,
                :status, :expires_at, presence: true
      validates :client_id, length: { maximum: 64 }
      validates :issuer, :sender_key_version, length: { maximum: 255 }
      validates :nonce, :dpop_jkt, length: { maximum: 128 }
      validates :return_path, length: { maximum: 2048 }
      validates :status, length: { maximum: 16 }, inclusion: { in: STATUSES }

      scope :active, -> { where(status: ACTIVE_STATUSES) }
    end

    def handle_digest!(handle)
      raise InvalidHandle unless handle.is_a?(String) && HANDLE_PATTERN.match?(handle)

      bytes = Base64.urlsafe_decode64(handle)
      raise InvalidHandle unless bytes.bytesize == 32 && Base64.urlsafe_encode64(bytes, padding: false) == handle

      Digest::SHA256.digest(bytes)
    rescue ArgumentError
      raise InvalidHandle
    end

    def with_slot(handle_digest)
      unless handle_digest.is_a?(String) && handle_digest.bytesize == 32
        raise ArgumentError, "a full slot digest is required"
      end

      key = Digest::SHA256.digest("rp-login-slot:#{self::REALM}:#{self::CLIENT_ID}:".b + handle_digest).unpack1("q>")
      superclass.connected_to(role: :writing) do
        transaction(requires_new: true) do
          connection = lease_connection
          connection.execute("SELECT pg_advisory_xact_lock(#{connection.quote(key)})")
          yield
        end
      end
    end
  end

  public

  def live?(now: nil)
    status.in?(ACTIVE_STATUSES) && expires_at > (now || self.class.database_now)
  end

  # The caller holds the slot lock before acquiring the attempt row lock.
  def transition_locked!(target)
    lock!
    return false unless TRANSITIONS.fetch(status, []).include?(target)

    now = self.class.database_now
    return false unless (target == "expired") == (now >= expires_at)

    update!(status: target)
    true
  end
end
