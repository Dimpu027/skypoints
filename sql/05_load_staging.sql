USE CATALOG workspace;
USE SCHEMA skypoints;

-- Reference date for Age and Stale_Member. Production: today. Override for a reproducible demo.
DECLARE OR REPLACE VARIABLE v_as_of_date DATE DEFAULT current_date();

-- Helper 1: turn the text 'NULL' or blank into a real NULL
CREATE OR REPLACE FUNCTION clean_str(s STRING) RETURNS STRING
RETURN CASE WHEN s IS NULL OR upper(trim(s)) IN ('', 'NULL') THEN NULL ELSE trim(s) END;

-- Helper 2: USA dates have no separators (6152022, 12282021). Rebuild as M/d/yyyy, then parse.
CREATE OR REPLACE FUNCTION parse_usa_date(s STRING) RETURNS DATE
RETURN try_to_date(
  CASE
    WHEN s IS NULL OR NOT s RLIKE '^[0-9]{6,8}$' THEN NULL
    WHEN length(s) = 8 THEN concat(substr(s,1,2), '/', substr(s,3,2), '/', substr(s,5,4))
    WHEN length(s) = 6 THEN concat(substr(s,1,1), '/', substr(s,2,1), '/', substr(s,3,4))
    -- length 7 is ambiguous: month = first digit if the next two digits are a valid day
    WHEN CAST(substr(s,2,2) AS INT) BETWEEN 1 AND 31
         THEN concat(substr(s,1,1), '/', substr(s,2,2), '/', substr(s,4,4))
    ELSE concat(substr(s,1,2), '/', substr(s,3,1), '/', substr(s,4,4))
  END, 'M/d/yyyy');

-- Re-runnable for the demo
TRUNCATE TABLE stg_members;
TRUNCATE TABLE rejects_members;

-- Parsed rows plus a "reasons" column (empty string = row is good)
CREATE OR REPLACE TEMP VIEW v_parsed AS
WITH c AS (
  SELECT source_system, source_file, source_file_date, row_seq, load_ts,
         clean_str(member_name)      AS member_name,
         clean_str(member_id)        AS member_id,
         clean_str(enrollment_date)  AS enr_raw,
         clean_str(last_flight_date) AS flt_raw,
         clean_str(tier_code)        AS tier_code,
         clean_str(agent_name)       AS agent_name,
         clean_str(state)            AS state,
         upper(clean_str(country))   AS country_raw,
         clean_str(post_code)        AS post_raw,
         clean_str(dob)              AS dob_raw,
         clean_str(is_active)        AS is_active
  FROM landing_members
),
p AS (
  SELECT c.*,
    CASE source_system
      WHEN 'PIPE'    THEN try_to_date(enr_raw, 'yyyyMMdd')
      WHEN 'AUS_CSV' THEN try_to_date(enr_raw, 'yyyy-MM-dd')
      WHEN 'IND_CSV' THEN try_to_date(enr_raw, 'M/d/yyyy')
      WHEN 'USA_CSV' THEN parse_usa_date(enr_raw) END AS enrollment_date,
    CASE source_system
      WHEN 'PIPE'    THEN try_to_date(flt_raw, 'yyyyMMdd')
      WHEN 'AUS_CSV' THEN try_to_date(flt_raw, 'yyyy-MM-dd')
      WHEN 'IND_CSV' THEN try_to_date(flt_raw, 'M/d/yyyy')
      WHEN 'USA_CSV' THEN parse_usa_date(flt_raw) END AS flight_date,
    CASE source_system
      WHEN 'PIPE'    THEN try_to_date(dob_raw, 'ddMMyyyy')
      WHEN 'AUS_CSV' THEN try_to_date(dob_raw, 'yyyy-MM-dd')
      WHEN 'IND_CSV' THEN try_to_date(dob_raw, 'M/d/yyyy')
      ELSE NULL END AS dob
  FROM c
)
SELECT p.*, m.country_code,
  concat_ws('; ',
    IF(member_name IS NULL, 'MISSING_MEMBER_NAME', NULL),
    IF(member_id IS NULL, 'MISSING_MEMBER_ID', NULL),
    IF(enr_raw IS NULL, 'MISSING_ENROLLMENT_DATE', NULL),
    IF(enr_raw IS NOT NULL AND enrollment_date IS NULL, 'INVALID_ENROLLMENT_DATE', NULL),
    IF(flt_raw IS NOT NULL AND flight_date IS NULL, 'INVALID_FLIGHT_DATE', NULL),
    IF(dob_raw IS NOT NULL AND dob IS NULL, 'INVALID_DOB', NULL),
    IF(m.country_code IS NULL, 'UNMAPPED_COUNTRY', NULL)
  ) AS reasons
FROM p LEFT JOIN country_map m ON p.country_raw = m.raw_code;

-- Good rows -> staging (with derived columns)
INSERT INTO stg_members
SELECT
  CASE WHEN source_system = 'PIPE' THEN member_id
       ELSE concat(country_code, '-', member_id) END AS member_key,
  member_id, member_name, enrollment_date, flight_date, tier_code, agent_name, state,
  country_code, try_cast(post_raw AS INT), dob, is_active,
  CAST(floor(months_between(v_as_of_date, dob) / 12) AS INT) AS age,
  datediff(v_as_of_date, flight_date) > 90                   AS stale_member,
  v_as_of_date, source_system, source_file, source_file_date, row_seq, load_ts
FROM v_parsed
WHERE reasons = '';

-- Bad rows -> rejects (original values kept as JSON)
INSERT INTO rejects_members
SELECT source_system, source_file, member_id,
       to_json(struct(member_name, member_id, enr_raw, flt_raw, dob_raw, country_raw)),
       reasons, load_ts
FROM v_parsed
WHERE reasons <> '';
