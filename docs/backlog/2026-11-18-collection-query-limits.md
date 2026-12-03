# Membership query costs and avatar group storage limits

Status: Deferred for separate membership and avatar owner decisions. Static review on 2026-11-18.

## Membership summaries

An authenticated APP or ORG actor who can view an organization and list its memberships can request
its detail view. Although the membership list reads 51 rows for a 50-row page, the embedded summary
on the detail view loads all membership rows. It evaluates visibility per row using a database
existence check and evaluates edit authority for each visible entry. Database work and memory usage
therefore grow with the whole organization's roster, including rows the caller cannot see. The
review did not measure latency or establish a service outage.
[APP directory](../../app/controllers/base/app/api/v0/membership/directory_controller.rb#L56),
[ORG summary](../../app/controllers/base/org/api/v0/membership/directory_controller.rb#L123),
[membership ownership check](../../app/policies/organization_membership_policy.rb#L59).

Decide how many authorized memberships an organization detail page needs. A separately paginated
list or a bounded summary over an authorized relation could preserve the page's visibility rules. If
selected, compare query count and memory for organizations with different roster sizes.

## Avatar groups

Group creation requires an authenticated APP actor with a selectable account and the
`avatar.group.manage` permission. The writer checks membership under lock and persists each new
group and its ownership period in a transaction. The owner accepts a name and description. The model
checks name presence and the database stores the description as text. The reviewed writer, model and
schema have no per-account group-count limit or explicit description-length limit. The scoped index
serializes the whole visible group collection, including descriptions.
[Browser entry](../../app/controllers/base/app/groups_controller.rb#L21),
[owner index and write](../../app/controllers/base/app/api/v0/avatar/groups_controller.rb#L39),
[group policy](../../app/policies/avatar_group_policy.rb#L26),
[group writer](../../app/services/group_management/create.rb#L30),
[model](../../app/models/avatar_group.rb#L46), [schema](../../db/avatar_structure.sql#L850).

The APP browser request limit is 300 requests per minute per IP. The JSON middleware caps a single
JSON body at 1 MiB. Neither limit determines cumulative storage. Decide whether expected group
counts and description lengths justify explicit quotas, which owner should enforce them under
concurrent writes, and whether the group index should be paginated. Existing record sizes, growth,
upstream limits and storage costs remain unmeasured. No quota value has been selected.
[Browser limit](../../app/controllers/base/app/application_controller.rb#L72),
[JSON request limit](../../lib/request_body_size_limit.rb#L14).
