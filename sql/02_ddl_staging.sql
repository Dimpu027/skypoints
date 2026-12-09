-- STAGING: typed and cleaned, with derived columns.
CREATE OR REPLACE TABLE workspace.skypoints.stg_members (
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
  age              INT,      -- derived from dob
  stale_member     BOOLEAN,  -- derived: days since flight_date > 90
  as_of_date       DATE,     -- date used for age/stale calculation
  source_system    STRING,
  source_file      STRING,
  source_file_date DATE,
  row_seq          BIGINT,   -- position of the record within its source file
  load_ts          TIMESTAMP
);

-- REJECTS: rows that failed validation, kept with the reason.
CREATE OR REPLACE TABLE workspace.skypoints.rejects_members (
  source_system  STRING,
  source_file    STRING,
  member_id      STRING,
  raw_row        STRING,    -- the full original row as JSON text
  reject_reason  STRING,
  load_ts        TIMESTAMP
);

-- COUNTRY MAP: the ONLY place a country is configured. It standardises raw country
-- codes and names the per-country view over the members table. Adding a country is
-- one INSERT here; the load, the target and the views all follow automatically.
CREATE OR REPLACE TABLE workspace.skypoints.country_map (
  raw_code     STRING,
  country_code STRING,
  target_table STRING    -- name of the per-country view over members
);

INSERT INTO workspace.skypoints.country_map VALUES
  ('IND',  'IND',  'member_india'),
  ('USA',  'USA',  'member_usa'),
  ('AUS',  'AUS',  'member_australia'),
  ('AU',   'AUS',  'member_australia'),
  ('PHIL', 'PHIL', 'member_philippines'),
  ('CAN',  'CAN',  'member_canada');
