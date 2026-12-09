-- TARGET v2: ONE unified members table holding every country (v1 had three
-- hard-coded per-country tables; members from unmapped countries like PHIL/CAN
-- were rejected). Per-country access is provided by views created from
-- country_map - see notebooks/run_pipeline. A member that changes country is a
-- plain UPDATE; no cross-table DELETEs are needed any more.
CREATE OR REPLACE TABLE workspace.skypoints.members (
  member_key       STRING,   -- unique identity (pipe: member_id; CSV: country-id)
  member_id        STRING,
  member_name      STRING,
  enrollment_date  DATE,
  flight_date      DATE,
  tier_code        STRING,
  agent_name       STRING,
  state            STRING,
  country_code     STRING,   -- standardised via country_map (IND / USA / AUS / PHIL / CAN / ...)
  post_code        INT,
  dob              DATE,
  is_active        STRING,
  age              INT,
  stale_member     BOOLEAN,
  as_of_date       DATE,
  source_system    STRING,   -- audit: which feed the winning record came from
  source_file      STRING,
  source_file_date DATE,
  row_seq          BIGINT,
  load_ts          TIMESTAMP
);
