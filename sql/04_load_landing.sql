-- Re-runnable for the demo. In production landing would append per file.
-- All file patterns are WILDCARDS, so a new day's file (members_YYYYMMDD.txt,
-- redemptions_*.json, or another per-country CSV) is picked up with no change here.
TRUNCATE TABLE workspace.skypoints.landing_members;
TRUNCATE TABLE workspace.skypoints.landing_redemptions;

-- Feed date of a file = the YYYYMMDD in its file name, else the file's modification
-- date. This is the primary "how recent is this record" key, and it is stable across
-- re-runs (unlike load_ts, which changes on every reload).
-- row_seq = the row's position inside its file, so two records of the same member
-- inside one file are resolved deterministically (the later row wins).

-- 1) PIPE FILE: starts with '|', so column 1 is empty; rec_type is H (header) or D (detail).
INSERT INTO workspace.skypoints.landing_members
SELECT 'PIPE', member_name, member_id, enrollment_date, last_flight_date, tier_code,
       agent_name, state, country, NULL, dob, is_active,
       file_name, feed_date, row_seq, current_timestamp()
FROM (
  SELECT member_name, member_id, enrollment_date, last_flight_date, tier_code,
         agent_name, state, country, dob, is_active, rec_type,
         _metadata.file_name AS file_name,
         coalesce(try_to_date(regexp_extract(_metadata.file_name, '([0-9]{8})', 1), 'yyyyMMdd'),
                  CAST(_metadata.file_modification_time AS DATE)) AS feed_date,
         row_number() OVER (PARTITION BY _metadata.file_name
                            ORDER BY monotonically_increasing_id()) AS row_seq
  FROM read_files(
    '/Volumes/workspace/skypoints/landing_files/members_*.txt',
    format => 'csv', header => false, sep => '|',
    schema => 'empty STRING, rec_type STRING, member_name STRING, member_id STRING,
               enrollment_date STRING, last_flight_date STRING, tier_code STRING,
               agent_name STRING, state STRING, country STRING, dob STRING, is_active STRING')
)
WHERE rec_type = 'D';

-- 2) AUS CSV (header is skipped; columns are mapped by position)
INSERT INTO workspace.skypoints.landing_members
SELECT 'AUS_CSV', name, id, enroll, flight, tier, NULL, NULL, 'AUS', NULL, dob, NULL,
       file_name, feed_date, row_seq, current_timestamp()
FROM (
  SELECT name, id, enroll, flight, tier, dob,
         _metadata.file_name AS file_name,
         coalesce(try_to_date(regexp_extract(_metadata.file_name, '([0-9]{8})', 1), 'yyyyMMdd'),
                  CAST(_metadata.file_modification_time AS DATE)) AS feed_date,
         row_number() OVER (PARTITION BY _metadata.file_name
                            ORDER BY monotonically_increasing_id()) AS row_seq
  FROM read_files(
    '/Volumes/workspace/skypoints/landing_files/AUS_*.csv',
    format => 'csv', header => true,
    schema => 'id STRING, name STRING, tier STRING, dob STRING, enroll STRING, flight STRING')
);

-- 3) IND CSV (the "Individual or Corporate" column is not in the spec, so it is dropped)
INSERT INTO workspace.skypoints.landing_members
SELECT 'IND_CSV', name, id, enroll, flight, tier, NULL, NULL, 'IND', NULL, dob, NULL,
       file_name, feed_date, row_seq, current_timestamp()
FROM (
  SELECT name, id, enroll, flight, tier, dob,
         _metadata.file_name AS file_name,
         coalesce(try_to_date(regexp_extract(_metadata.file_name, '([0-9]{8})', 1), 'yyyyMMdd'),
                  CAST(_metadata.file_modification_time AS DATE)) AS feed_date,
         row_number() OVER (PARTITION BY _metadata.file_name
                            ORDER BY monotonically_increasing_id()) AS row_seq
  FROM read_files(
    '/Volumes/workspace/skypoints/landing_files/IND_*.csv',
    format => 'csv', header => true,
    schema => 'id STRING, name STRING, dob STRING, tier STRING, enroll STRING, ind_corp STRING, flight STRING')
);

-- 4) USA CSV (no DOB column in this file)
INSERT INTO workspace.skypoints.landing_members
SELECT 'USA_CSV', name, id, enroll, flight, tier, NULL, NULL, 'USA', NULL, NULL, NULL,
       file_name, feed_date, row_seq, current_timestamp()
FROM (
  SELECT name, id, enroll, flight, tier,
         _metadata.file_name AS file_name,
         coalesce(try_to_date(regexp_extract(_metadata.file_name, '([0-9]{8})', 1), 'yyyyMMdd'),
                  CAST(_metadata.file_modification_time AS DATE)) AS feed_date,
         row_number() OVER (PARTITION BY _metadata.file_name
                            ORDER BY monotonically_increasing_id()) AS row_seq
  FROM read_files(
    '/Volumes/workspace/skypoints/landing_files/USA_*.csv',
    format => 'csv', header => true,
    schema => 'id STRING, name STRING, tier STRING, enroll STRING, flight STRING')
);

-- 5) JSON FEED: one raw JSON line per row; flattened in a later step
INSERT INTO workspace.skypoints.landing_redemptions
SELECT value, _metadata.file_name, current_timestamp()
FROM read_files(
  '/Volumes/workspace/skypoints/landing_files/redemptions_*.json',
  format => 'text');
