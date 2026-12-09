-- LANDING: raw data exactly as received. Everything is STRING so loads never fail on bad data.
CREATE OR REPLACE TABLE workspace.skypoints.landing_members (
  source_system    STRING,   -- PIPE | AUS_CSV | IND_CSV | USA_CSV (decides date format later)
  member_name      STRING,
  member_id        STRING,
  enrollment_date  STRING,
  last_flight_date STRING,
  tier_code        STRING,
  agent_name       STRING,
  state            STRING,
  country          STRING,   -- raw code from file (CSV: taken from the filename)
  post_code        STRING,
  dob              STRING,
  is_active        STRING,
  source_file      STRING,   -- audit: which file the row came from
  source_file_date DATE,     -- audit: date of the file (used as a tie-break)
  load_ts          TIMESTAMP -- audit: when we loaded it
);

-- Raw JSON feed: one line of JSON per row, kept as text.
CREATE OR REPLACE TABLE workspace.skypoints.landing_redemptions (
  raw_json    STRING,
  source_file STRING,
  load_ts     TIMESTAMP
);
