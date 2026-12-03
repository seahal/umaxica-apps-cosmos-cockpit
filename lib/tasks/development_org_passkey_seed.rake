# frozen_string_literal: true

# The verification browser keeps the private keys. This local task accepts public
# registration output on stdin and deliberately grants no Operator capabilities.
if Rails.env.development?
  require "cose/key/ec2"

  namespace :development do
    desc "Create a local Operator from two browser-generated WebAuthn public credentials on stdin"
    task org_passkey_seed: :environment do
      unless Rails.env.development? &&
          Operator.connection_db_config.database == "development_org_zenith_db" &&
          Operator.connection_db_config.configuration_hash[:host] == "127.0.0.1"
        abort "The Operator passkey seed requires the local development database"
      end

      begin
        input = $stdin.read(8193)
        raise ArgumentError unless input && input.bytesize <= 8192

        registration = JSON.parse(input)
        raise ArgumentError unless registration.is_a?(Hash)
        user_handle = registration.fetch("user_handle")
        credentials = registration.fetch("credentials")
        decode = lambda do |value, min, max|
          unless value.is_a?(String) && value.bytesize <= 2048 && value.match?(/\A[A-Za-z0-9_-]+\z/)
            raise ArgumentError
          end

          bytes = Base64.urlsafe_decode64(value)
          unless bytes.bytesize.between?(min, max) && Base64.urlsafe_encode64(bytes, padding: false) == value
            raise ArgumentError
          end

          bytes
        end
        decode.call(user_handle, 32, 32)
        raise ArgumentError unless credentials.is_a?(Array) && credentials.size == 2

        passkeys = credentials.map do |credential|
          raise ArgumentError unless credential.is_a?(Hash)

          id = credential.fetch("id")
          decode.call(id, 1, 1023)
          spki = decode.call(credential.fetch("spki"), 91, 91)
          public_key = OpenSSL::PKey.read(spki)
          unless public_key.is_a?(OpenSSL::PKey::EC) && !public_key.private? &&
              public_key.group.curve_name == "prime256v1" && public_key.public_to_der == spki
            raise ArgumentError
          end
          public_key.check_key
          point = public_key.public_key.to_octet_string(:uncompressed)
          cose = COSE::Key::EC2.new(alg: -7, crv: 1, x: point.byteslice(1, 32), y: point.byteslice(33, 32))
          {
            webauthn_id: id, public_key: Base64.urlsafe_encode64(cose.serialize, padding: false),
            description: "Local development passkey",
          }
        end
        raise ArgumentError unless passkeys.pluck(:webauthn_id).uniq.size == 2 && passkeys.pluck(:public_key).uniq.size == 2

        Operator.transaction do
          operator = Operator.create!(
            status_id: OperatorStatus::ACTIVE, security_mode_id: OperatorSecurityMode::ADVANCED,
            webauthn_user_handle: user_handle,
          )
          passkeys.each do |attributes|
            PasskeyRegistrationOperation.call!(
              actor: operator, passkey_class: OperatorPasskey, attributes:,
              audit: { event_type: "passkey.registered.settings", surface: "org", metadata: { source: "development" } },
            )
          end
        end
      rescue JSON::ParserError, KeyError, ArgumentError, OpenSSL::PKey::PKeyError,
             ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
        abort "Provide one fresh WebAuthn user handle and two distinct ES256 public registration records"
      end

      puts "Local development Operator and two passkeys created"
    end
  end
end
