# frozen_string_literal: true

class ClientWithdrawalExportOperation
  MAX_CONTACTS = 500
  MAX_BYTES = 1_048_576

  class LimitExceeded < StandardError; end

  class << self
    public

    def request!(session:)
      session.with_authorization do |policy, now|
        raise ClientExitSession::Unavailable unless policy.request_export?

        confirmation = policy.confirmation
        open_exports(confirmation).first || ClientWithdrawalExport.create!(
          client_id: confirmation.client_id, client_withdrawal_confirmation: confirmation,
          public_id: PublicId.generate, status: "requested", requested_at: now, status_changed_at: now,
        )
      end
    end

    def download!(session:, public_id:)
      session.with_authorization do |policy, _now|
        raise ClientExitSession::Unavailable unless policy.download?

        export = open_exports(policy.confirmation).find_by!(public_id: public_id, status: "ready")
        ClientWithdrawalExportFile.find_by!(client_withdrawal_export_id: export.id)
      end
    end

    def generate!(export_id:)
      payload =
        with_locked_export(export_id) do |export, policy, now|
          next unless export.status.in?(%w(requested generating))

          unless policy.request_export?
            withdraw!(export, now:)
            next
          end

          export.transition_locked!(to: "generating", now: now) if export.status == "requested"
          export_payload(policy.confirmation, now:)
        rescue LimitExceeded
          export.transition_locked!(to: "failed", now: now)
          nil
        end
      return unless payload

      with_locked_export(export_id) do |export, policy, now|
        next unless export.status == "generating"

        unless policy.request_export?
          withdraw!(export, now:)
          next
        end

        ClientWithdrawalExportFile.create!(
          client_withdrawal_export: export, payload: payload,
          byte_size: payload.bytesize, sha256: Digest::SHA256.hexdigest(payload),
        )
        export.transition_locked!(to: "ready", now: now)
      end
    end

    def cleanup!(export_id:)
      with_locked_export(export_id) do |export, policy, now|
        withdraw!(export, now:) if export.status.in?(ClientWithdrawalExport::OPEN_STATUSES) && !policy.download?
      end
    end

    # The caller already holds the Client lock in the recovery or termination transaction.
    def revoke_for_confirmation!(confirmation:, now:)
      open_exports(confirmation).find_each { |export| withdraw!(export, now: now) }
    end

    private

    def open_exports(confirmation)
      ClientWithdrawalExport.where(
        client_id: confirmation.client_id, client_withdrawal_confirmation_id: confirmation.id,
        status: ClientWithdrawalExport::OPEN_STATUSES,
      )
    end

    def with_locked_export(export_id)
      AppZenithRecord.connected_to(role: :writing) do
        Client.transaction do
          candidate = ClientWithdrawalExport.find(export_id)
          client = Client.lock.find(candidate.client_id)
          export = ClientWithdrawalExport.lock.find(export_id)
          confirmation = ClientWithdrawalConfirmation.find(export.client_withdrawal_confirmation_id)
          now = Client.database_now
          policy = ClientExitPolicy.new(confirmation: confirmation, client: client, now: now)
          yield export, policy, now
        end
      end
    end

    def withdraw!(export, now:)
      ClientWithdrawalExportFile.find_by(client_withdrawal_export_id: export.id)&.destroy!
      export.transition_locked!(to: "withdrawn", now: now)
    end

    def export_payload(confirmation, now:)
      client = Client.find(confirmation.client_id)
      emails = ClientEmail.effective_binding.where(user_id: client.id)
      telephones = ClientTelephone.effective_binding.where(user_id: client.id)
      payload =
        JSON.generate(
          format: "umaxica-withdrawal-export/1",
          generated_at: now.utc.iso8601(6),
          account: { public_id: client.public_id, created_at: client.created_at.utc.iso8601(6) },
          emails: export_contacts(emails, :address),
          telephones: export_contacts(telephones, :number),
          withdrawal: {
            confirmed_at: confirmation.confirmed_at.utc.iso8601(6),
            access_deadline_at: confirmation.access_deadline_at.utc.iso8601(6),
          },
        )
      raise LimitExceeded, "Withdrawal export exceeds the maximum document size" if payload.bytesize > MAX_BYTES

      payload
    end

    def export_contacts(scope, field)
      values = scope.order(:id).limit(MAX_CONTACTS + 1).pluck(field)
      raise LimitExceeded, "Withdrawal export exceeds the maximum contact count" if values.size > MAX_CONTACTS

      values.map { |value| { field => value } }
    end
  end
end
