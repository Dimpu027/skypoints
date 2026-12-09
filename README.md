# SkyPoints Member Pipeline

Loads daily member files (a pipe-delimited file and country CSVs) and a JSON redemption
feed, cleans them, splits members into per-country tables ("latest record wins"), and
validates the result. Built and tested on Databricks (Delta tables, Spark SQL).

## Flow
Landing (raw strings) -> Staging (typed + Age + Stale_Member) -> Country tables (MERGE)
Bad rows -> `rejects_members` with the reason.
JSON feed -> `redemptions` (one row per transaction) -> `v_redemptions_with_member`.

## How to run
1. In Databricks, run `sql/00_setup.sql` to create the schema and volume.
2. Upload everything in `data/sample/` and `sql/` to
   `/Volumes/workspace/skypoints/landing_files/`.
3. Open a Python notebook with the code from `notebooks/run_pipeline.py`, set the widgets
   (`as_of_date` blank = today, `rebuild_tables` = yes on the first run), then **Run all**.
4. The run ends with a validation table. If any ERROR check fails, the notebook stops
   with an exception.

## Files
| File | Purpose |
|---|---|
| `sql/00_setup.sql` | Schema and volume |
| `sql/01-03` | DDL: landing, staging, rejects, country map, country targets |
| `sql/04_load_landing.sql` | Load landing (pipe file, 3 country CSVs, JSON) |
| `sql/05_load_staging.sql` | Clean, type, derive Age and Stale_Member, route bad rows to rejects |
| `sql/06_split_targets.sql` | Latest record wins, remove from old country, MERGE into targets |
| `sql/07_redemptions.sql` | Flatten JSON, create the join view to members |
| `sql/08_validations.sql` | Validations (ERROR / WARN) |
| `notebooks/run_pipeline.py` | Runs 00-08 in order and fails on any ERROR check |
| `docs/design.md` | Join explanation and scale notes |

## Key decisions and assumptions
- Latest record wins by Flight_Date, then source_file_date, then load_ts.
- CSV member IDs are country-local, so their key is `<country>-<id>`; pipe IDs are global.
- Country codes are standardised through `country_map` (AU -> AUS). Countries without a
  target table (for example PHIL, CAN) are rejected as UNMAPPED_COUNTRY.
- Pipe DOB is read as ddMMyyyy (the spec does not say). USA dates have no separators;
  ambiguous 7-digit dates follow a documented rule.
- Stale_Member = days since Flight_Date > 90, measured against `as_of_date`.
  A NULL flight date gives a NULL flag.
- JSON redemptions are deduplicated by txn_id.

## Data issues handled
NULL written as text, invalid dates (month 13), mixed date formats, missing mandatory
name, unmapped countries, short IDs (warning), a member appearing in two countries,
an undeclared extra column (IND), and IDs that repeat across country files.

## Known limits
- Landing is truncated on each run for the demo. Production would append per file.
- CSV members cannot join to the JSON feed because they have no global ID.
- The per-country blocks in `06` are written out. With many countries they would be
  driven from `country_map`.
- Rows carried over from earlier days keep their old Age and Stale_Member until the
  next load recomputes them.

## AI usage
AI was used to plan the design, draft the SQL, and debug. Every step was run and checked
against expected row counts and the validation checks.
