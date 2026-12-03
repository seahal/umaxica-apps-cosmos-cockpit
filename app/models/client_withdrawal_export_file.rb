# frozen_string_literal: true

class ClientWithdrawalExportFile < AppPrincipalRecord
  belongs_to :client_withdrawal_export, inverse_of: :client_withdrawal_export_file

  encrypts :payload
  self.filter_attributes += [:payload]

  attr_readonly :client_withdrawal_export_id, :payload, :byte_size, :sha256
end
