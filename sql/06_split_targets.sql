USE CATALOG workspace;
USE SCHEMA skypoints;

-- 1) Winner per member: this batch's staging rows + the current members row for the
--    same key. (Materialised as a table: a view would change meaning after the MERGE.)
--    "Latest record" is ranked by FEED recency, not by flight date:
--      a) source_file_date DESC - the date of the feed file the record came from.
--         Stable across re-runs, so reloading an old file can never resurrect a
--         superseded record.
--      b) load_ts DESC - a same-day correction re-sent in a later load wins.
--      c) row_seq DESC - the record's position in its file; for two records of the
--         same member inside one file, the later row wins.
--    Flight date is business data: a correction describing an older flight must
--    still win, so it never takes part in the ranking.
CREATE OR REPLACE TABLE tmp_winners AS
WITH incoming AS (
  SELECT member_key, member_id, member_name, enrollment_date, flight_date, tier_code,
         agent_name, state, country_code, post_code, dob, is_active, age, stale_member,
         as_of_date, source_system, source_file, source_file_date, row_seq, load_ts
  FROM stg_members
),
existing AS (   -- only members in this batch, so we never scan the whole target
  SELECT member_key, member_id, member_name, enrollment_date, flight_date, tier_code,
         agent_name, state, country_code, post_code, dob, is_active, age, stale_member,
         as_of_date, source_system, source_file, source_file_date, row_seq, load_ts
  FROM members
  WHERE member_key IN (SELECT member_key FROM incoming)
),
ranked AS (
  SELECT *, row_number() OVER (
           PARTITION BY member_key
           ORDER BY source_file_date DESC NULLS LAST,
                    load_ts DESC,
                    row_seq DESC NULLS LAST) AS rn
  FROM (SELECT * FROM incoming UNION ALL SELECT * FROM existing)
)
SELECT * EXCEPT (rn) FROM ranked WHERE rn = 1;

-- 2) Upsert the winners into the single unified target. A member that changes
--    country is a plain UPDATE; there are no per-country tables to keep in sync.
MERGE INTO members t
USING tmp_winners s
ON t.member_key = s.member_key
WHEN MATCHED THEN UPDATE SET *
WHEN NOT MATCHED THEN INSERT *;
