# typed: false
# frozen_string_literal: true

class RpBaseOrgOpSessionTombstone < RpBaseOrgRecord
  self.table_name = "rp_op_session_tombstones"
  self.primary_key = %i(issuer realm client_id sid)

  validates :issuer, :realm, :client_id, :sid, :revoked_at, presence: true
end
