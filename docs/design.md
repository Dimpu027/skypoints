# Design notes

## Joining redemptions back to members
- Redemptions are stored as one row per transaction (`redemptions`).
- Join key: `redemptions.member_id = member_key`. For the pipe-file feed, `member_key` is
  the global Member_Id, so the join is exact.
- Members live in three country tables, so `v_members_all` unions them and
  `v_redemptions_with_member` joins on top of it. A LEFT JOIN is used so orphan
  transactions (member not found) stay visible for validation.
- Because a member lives in exactly one country table (latest record wins), the join
  never double counts.
- Limitation: CSV sources use country-local IDs, so they cannot be joined to the JSON
  feed. The source should provide a global member ID.

## Scale (billions of rows/day)
- Set-based SQL only (MERGE, ROW_NUMBER); no row-by-row Python.
- Production: partition/cluster the targets by member_key, and process incrementally
  per file (landing appends, not truncates).
- Targets are looked up only for members present in the current batch.
