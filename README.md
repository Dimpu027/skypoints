# SkyPoints Member Pipeline (v2)

Loads daily member files (a pipe-delimited file and country CSVs) and a JSON redemption
feed, cleans them, keeps the latest record per member in a single `members` target,
and validates the result. Built and tested on Databricks (Delta tables, Spark SQL).

## What changed since v1 (review feedback)
- **The latest record is no longer chosen by flight date.** A record's recency is a
  property of the *feed* it arrived in, not of the business data inside it. Ranking is
  now: source file date, then load timestamp, then row position in the file. A
  correction with an *older* flight date correctly wins because it arrived later, and
  reloading an old file can never resurrect a superseded record.
- **No hard-coded country tables.** The three per-country tables and their hand-written
  DELETE+MERGE blocks are replaced by one `members` target plus per-country views
  generated from `country_map`. PHIL and CAN are configured and load normally; only
  codes genuinely missing from `country_map` are rejected as `UNMAPPED_COUNTRY`.
  Adding a country is a single `INSERT` into `country_map`.
- **Automated tests.** `notebooks/test_pipeline` runs the whole pipeline and asserts
  landing/staging/reject counts, PHIL/CAN loading, latest-record selection (including
  a day-2 correction with an earlier flight date), adding a brand-new country by config
  only, redemptions, and the validation gate.

## Flow
Landing (raw strings) -> Staging (typed + Age + Stale_Member) -> `members`
(latest record wins, MERGE) -> per-country views (`member_india`, `member_usa`, ...).
Bad rows -> `rejects_members` with the reason.
JSON feed -> `redemptions` (one row per transaction) -> `v_redemptions_with_member`.

## How to run
1. In Databricks, open `notebooks/run_pipeline`, leave `repo_dir` pointing at this
   repo, and **Run all**. The notebook stages the sample feeds from `data/sample/`
   into the landing volume itself - there is no manual upload step.
   Widgets: `as_of_date` (blank = today), `rebuild_tables` = yes on the first run.
2. Run `notebooks/test_pipeline` the same way to execute the automated test suite.
3. The run ends with a validation table. If any ERROR check fails, the notebook stops
   with an exception.

## Files
| File | Purpose |
|---|---|
| `sql/00_setup.sql` | Schema and volume |
| `sql/01-03` | DDL: landing, staging, country map, unified members target |
| `sql/04_load_landing.sql` | Load landing (pipe file, country CSVs, JSON; wildcard file patterns) |
| `sql/05_load_staging.sql` | Clean, type, derive Age and Stale_Member, route bad rows to rejects |
| `sql/06_split_targets.sql` | Latest record wins (feed recency), MERGE into `members` |
| `sql/07_redemptions.sql` | Flatten JSON, create the join view to members |
| `sql/08_validations.sql` | Validations (ERROR / WARN) |
| `notebooks/run_pipeline` | Stages feeds, runs 00-08, builds per-country views, fails on any ERROR check |
| `notebooks/test_pipeline` | Automated tests for the whole pipeline |
| `docs/design.md` | Join explanation, latest-record rule, scale notes |

## Key decisions and assumptions
- Latest record wins by `source_file_date` DESC, then `load_ts` DESC, then `row_seq`
  DESC. Flight date is business data and never decides which record is newest.
- CSV member IDs are country-local, so their key is `<country>-<id>`; pipe IDs are global.
- Country codes are standardised through `country_map` (the only country config):
  `AU -> AUS`, and PHIL / CAN are configured. Codes absent from the map are rejected.
- Pipe DOB is read as ddMMyyyy (the spec does not say). USA dates have no separators;
  ambiguous 7-digit dates follow a documented rule.
- Stale_Member = days since Flight_Date > 90, measured against `as_of_date`.
  A NULL flight date gives a NULL flag.
- JSON redemptions are deduplicated by txn_id.

## Data issues handled
NULL written as text, invalid dates (month 13), mixed date formats, missing mandatory
name, unmapped countries, short IDs (warning), a member appearing twice in one file and
across files, an undeclared extra column (IND), and IDs that repeat across country files.

## Known limits
- Landing is truncated and reloaded on each run for the demo. Production would append
  per file; the winner rule is stable across reloads because it ranks by feed date
  first, not by load timestamp.
- CSV members cannot join to the JSON feed because they have no global ID.
- `row_seq` (position inside a file) assumes single-partition reads of one day's feed
  file, which holds at these feed sizes; for very large files a source-provided
  sequence would be safer.
- Rows carried over from earlier days keep their old Age and Stale_Member until the
  next load recomputes them.

## AI usage
AI was used to plan the design, draft the SQL, and debug. Every step is verified by the
automated tests in `notebooks/test_pipeline`.
