# Design notes

## Joining redemptions back to members
- Redemptions are stored as one row per transaction (`redemptions`).
- Join key: `redemptions.member_id = members.member_key`. For the pipe-file feed,
  `member_key` is the global Member_Id, so the join is exact.
- All members live in one `members` table, so `v_redemptions_with_member` is a plain
  LEFT JOIN onto it; orphan transactions (member not found) stay visible for
  validation.
- Because there is exactly one row per `member_key` (latest record wins), the join
  never double counts.
- Limitation: CSV sources use country-local IDs, so they cannot be joined to the JSON
  feed. The source should provide a global member ID.

## Which record is the "latest" one?
- v1 ranked candidates for a member by `flight_date DESC`. That is wrong: a flight
  date is business data. A correction record that arrives later but describes an
  older flight would lose to the stale record it was meant to replace.
- v2 ranks by feed recency, in this order:
  1. `source_file_date` - the date encoded in the feed file name (fallback: the
     file's modification date). Stable across re-runs, so reloading yesterday's file
     can never resurrect a superseded record.
  2. `load_ts` - a same-day correction re-sent in a later load wins.
  3. `row_seq` - the row's position in its file; for two records of the same member
     in one file, the later row (corrections are appended) wins.
- The day-2 scenario in `notebooks/test_pipeline` proves the fix: a correction with
  an earlier flight date replaces the current record.

## Countries: one target + config-driven views
- v1 had three hard-coded country tables and a hand-written DELETE+MERGE block per
  country; members from PHIL and CAN were rejected because no table existed for them.
- v2 stores every member in one `members` table keyed by `member_key`. A member that
  changes country is a plain UPDATE; the cross-table DELETE dance is gone.
- `country_map` is the only country configuration: raw code -> standard code -> view
  name. The pipeline creates one view per mapped country (`member_india`,
  `member_philippines`, ...) and drops views whose country left the map. Adding a
  country = one INSERT, no code change (proven for a new NZL country by the tests).
- Codes absent from the map are still rejected as `UNMAPPED_COUNTRY` - the correct
  behaviour for genuinely unknown countries, counted as a WARN for review.

## Scale (billions of rows/day)
- Set-based SQL only (MERGE, ROW_NUMBER); no row-by-row Python.
- One target table removes the per-country fan-out: the merge touches only members
  present in the current batch, and clustering by `member_key` is a single decision.
- File patterns are wildcards, so daily files accumulate in the volume and each run
  processes everything present (production: landing appends, not truncates).

## Tests
- `notebooks/test_pipeline` runs the full pipeline end to end, then asserts row
  counts, reject reasons, country routing (incl. PHIL/CAN and a brand-new country
  added by config only), the latest-record rule (incl. a day-2 correction with an
  earlier flight date), redemptions, and the ERROR gate. It restores the original
  state afterwards and asserts the rebuild is reproducible.
