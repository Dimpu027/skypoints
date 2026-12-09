USE CATALOG workspace;
USE SCHEMA skypoints;

-- Target: one row per redemption transaction
CREATE TABLE IF NOT EXISTS redemptions (
  txn_id          STRING,
  member_id       STRING,
  txn_date        DATE,
  partner         STRING,
  miles_redeemed  BIGINT,
  status          STRING,
  feed_date       DATE,
  source_file     STRING,
  load_ts         TIMESTAMP
);

-- Flatten (parse -> explode -> dedupe) and upsert by txn_id
MERGE INTO redemptions t
USING (
  SELECT txn_id, member_id, txn_date, partner, miles_redeemed, status,
         feed_date, source_file, load_ts
  FROM (
    SELECT r.txn_id, p.member_id,
           try_to_date(r.txn_date, 'yyyyMMdd')  AS txn_date,
           r.partner, r.miles_redeemed, upper(r.status) AS status,
           try_to_date(p.feed_date, 'yyyyMMdd') AS feed_date,
           p.source_file, p.load_ts,
           row_number() OVER (PARTITION BY r.txn_id
                              ORDER BY p.feed_date DESC, p.load_ts DESC) AS rn
    FROM (
      SELECT from_json(raw_json,
        'member_id STRING, feed_date STRING,
         redemptions ARRAY<STRUCT<txn_id: STRING, txn_date: STRING, partner: STRING,
                                  miles_redeemed: BIGINT, status: STRING>>') AS j,
        source_file, load_ts
      FROM landing_redemptions
    ) src
    LATERAL VIEW explode(src.j.redemptions) e AS r
    LATERAL VIEW inline_outer(array(struct(src.j.member_id AS member_id,
                                           src.j.feed_date AS feed_date,
                                           src.source_file AS source_file,
                                           src.load_ts AS load_ts))) p
  )
  WHERE rn = 1
) s
ON t.txn_id = s.txn_id
WHEN MATCHED THEN UPDATE SET *
WHEN NOT MATCHED THEN INSERT *;

-- All members across the three country tables (small view; the join lives here)
CREATE OR REPLACE VIEW v_members_all AS
SELECT *, 'member_india'     AS source_table FROM member_india
UNION ALL SELECT *, 'member_usa'       FROM member_usa
UNION ALL SELECT *, 'member_australia' FROM member_australia;

-- Redemptions joined to member profile (LEFT JOIN keeps orphan transactions visible)
CREATE OR REPLACE VIEW v_redemptions_with_member AS
SELECT r.txn_id, r.txn_date, r.partner, r.miles_redeemed, r.status,
       r.member_id, m.member_name, m.country_code, m.tier_code, m.stale_member
FROM redemptions r
LEFT JOIN v_members_all m ON r.member_id = m.member_key;
