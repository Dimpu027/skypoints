-- Re-runnable for the demo. In production landing would append per file.
TRUNCATE TABLE workspace.skypoints.landing_members;
TRUNCATE TABLE workspace.skypoints.landing_redemptions;

-- 1) PIPE FILE: starts with '|', so column 1 is empty; rec_type is H (header) or D (detail).
INSERT INTO workspace.skypoints.landing_members
SELECT 'PIPE', member_name, member_id, enrollment_date, last_flight_date, tier_code,
       agent_name, state, country, NULL, dob, is_active,
       _metadata.file_name,
       to_date(regexp_extract(_metadata.file_name, '([0-9]{8})', 1), 'yyyyMMdd'),
       current_timestamp()
FROM read_files(
  '/Volumes/workspace/skypoints/landing_files/members_20240115.txt',
  format => 'csv', header => false, sep => '|',
  schema => 'empty STRING, rec_type STRING, member_name STRING, member_id STRING,
             enrollment_date STRING, last_flight_date STRING, tier_code STRING,
             agent_name STRING, state STRING, country STRING, dob STRING, is_active STRING')
WHERE rec_type = 'D';

-- 2) AUS CSV (header is skipped; columns are mapped by position)
INSERT INTO workspace.skypoints.landing_members
SELECT 'AUS_CSV', name, id, enroll, flight, tier, NULL, NULL, 'AUS', NULL, dob, NULL,
       _metadata.file_name, current_date(), current_timestamp()
FROM read_files(
  '/Volumes/workspace/skypoints/landing_files/AUS_Sheet1_.csv',
  format => 'csv', header => true,
  schema => 'id STRING, name STRING, tier STRING, dob STRING, enroll STRING, flight STRING');

-- 3) IND CSV (the "Individual or Corporate" column is not in the spec, so it is dropped)
INSERT INTO workspace.skypoints.landing_members
SELECT 'IND_CSV', name, id, enroll, flight, tier, NULL, NULL, 'IND', NULL, dob, NULL,
       _metadata.file_name, current_date(), current_timestamp()
FROM read_files(
  '/Volumes/workspace/skypoints/landing_files/IND_in_.csv',
  format => 'csv', header => true,
  schema => 'id STRING, name STRING, dob STRING, tier STRING, enroll STRING, ind_corp STRING, flight STRING');

-- 4) USA CSV (no DOB column in this file)
INSERT INTO workspace.skypoints.landing_members
SELECT 'USA_CSV', name, id, enroll, flight, tier, NULL, NULL, 'USA', NULL, NULL, NULL,
       _metadata.file_name, current_date(), current_timestamp()
FROM read_files(
  '/Volumes/workspace/skypoints/landing_files/USA_in_.csv',
  format => 'csv', header => true,
  schema => 'id STRING, name STRING, tier STRING, enroll STRING, flight STRING');

-- 5) JSON FEED: one raw JSON line per row; flattened in a later step
INSERT INTO workspace.skypoints.landing_redemptions
SELECT value, _metadata.file_name, current_timestamp()
FROM read_files(
  '/Volumes/workspace/skypoints/landing_files/redemptions_20240115.json',
  format => 'text');
