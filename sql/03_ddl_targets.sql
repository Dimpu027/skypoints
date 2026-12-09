-- TARGETS: one table per country, same layout as staging's business columns.
CREATE OR REPLACE TABLE workspace.skypoints.member_india (
  member_key       STRING,
  member_id        STRING,
  member_name      STRING,
  enrollment_date  DATE,
  flight_date      DATE,
  tier_code        STRING,
  agent_name       STRING,
  state            STRING,
  country_code     STRING,
  post_code        INT,
  dob              DATE,
  is_active        STRING,
  age              INT,
  stale_member     BOOLEAN,
  as_of_date       DATE,
  source_file_date DATE,
  load_ts          TIMESTAMP
);

-- Same structure for the other countries.
CREATE OR REPLACE TABLE workspace.skypoints.member_usa
  AS SELECT * FROM workspace.skypoints.member_india WHERE 1 = 0;

CREATE OR REPLACE TABLE workspace.skypoints.member_australia
  AS SELECT * FROM workspace.skypoints.member_india WHERE 1 = 0;
