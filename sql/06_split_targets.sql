USE CATALOG workspace;
USE SCHEMA skypoints;

-- 1) Winner per member: today's staging rows + existing target rows for the same members.
--    (Materialised as a table: a view would change meaning after the DELETE below.)
CREATE OR REPLACE TABLE tmp_winners AS
WITH incoming AS (
  SELECT member_key, member_id, member_name, enrollment_date, flight_date, tier_code,
         agent_name, state, country_code, post_code, dob, is_active, age, stale_member,
         as_of_date, source_file_date, load_ts
  FROM stg_members
),
existing AS (   -- only members in this batch, so we never scan the whole target
  SELECT * FROM member_india     WHERE member_key IN (SELECT member_key FROM incoming)
  UNION ALL
  SELECT * FROM member_usa       WHERE member_key IN (SELECT member_key FROM incoming)
  UNION ALL
  SELECT * FROM member_australia WHERE member_key IN (SELECT member_key FROM incoming)
),
ranked AS (
  SELECT *, row_number() OVER (
           PARTITION BY member_key
           ORDER BY flight_date DESC NULLS LAST, source_file_date DESC, load_ts DESC) AS rn
  FROM (SELECT * FROM incoming UNION ALL SELECT * FROM existing)
)
SELECT * EXCEPT (rn) FROM ranked WHERE rn = 1;

-- 2) India: remove members who now belong elsewhere, then upsert the winners
DELETE FROM member_india
WHERE member_key IN (SELECT member_key FROM tmp_winners WHERE country_code <> 'IND');

MERGE INTO member_india t
USING (SELECT * FROM tmp_winners WHERE country_code = 'IND') s
ON t.member_key = s.member_key
WHEN MATCHED THEN UPDATE SET *
WHEN NOT MATCHED THEN INSERT *;

-- 3) USA
DELETE FROM member_usa
WHERE member_key IN (SELECT member_key FROM tmp_winners WHERE country_code <> 'USA');

MERGE INTO member_usa t
USING (SELECT * FROM tmp_winners WHERE country_code = 'USA') s
ON t.member_key = s.member_key
WHEN MATCHED THEN UPDATE SET *
WHEN NOT MATCHED THEN INSERT *;

-- 4) Australia
DELETE FROM member_australia
WHERE member_key IN (SELECT member_key FROM tmp_winners WHERE country_code <> 'AUS');

MERGE INTO member_australia t
USING (SELECT * FROM tmp_winners WHERE country_code = 'AUS') s
ON t.member_key = s.member_key
WHEN MATCHED THEN UPDATE SET *
WHEN NOT MATCHED THEN INSERT *;
