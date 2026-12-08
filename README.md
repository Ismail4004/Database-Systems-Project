# Multi-Sport Tournament Management System

CS 341 Database Systems, Fall 2026 (IBA Karachi). A PostgreSQL database for running football, cricket, basketball and tennis (singles, doubles and team) tournaments: entries, rosters, knockout draws and round robins, court scheduling, results, standings and player statistics. The business rules live in the database itself, as constraints, triggers and stored procedures.

## Run it (2 minutes)

You need **PostgreSQL 14 or newer** (pgAdmin comes with it). Nothing else.

1. Clone or pull the repo.
2. Build the database:
   - **Windows:** double-click `setup.bat`.
   - **Git Bash, macOS or Linux:** `./setup.sh`
3. Type your own `postgres` password when asked. It isn't stored anywhere.

The script recreates a database called `tournament_db`, loads the schema and the sample data, then runs every test. It ends with a PASS/FAIL table, and it only touches `tournament_db`.

Run it again whenever anyone changes a file in `sql/`. The database is always rebuilt from scratch, so it can't drift out of step with the files.

To browse the data, open pgAdmin, refresh **Databases**, then open `tournament_db` → Schemas → public. Try `SELECT * FROM v_points_table;` in the Query Tool.

**If something goes wrong:**
- *psql not found:* PostgreSQL isn't installed in the default folder. Add its `bin` folder to PATH.
- *password authentication failed:* use the password you chose when you installed PostgreSQL.
- *Different user or port:* set `PGUSER` or `PGPORT` before running the script.

## What's where

Owners: **A** Omer Qazi, **B** Junaid Ahmed, **C** Muhammad Ismail.

| Path | Contents | Owner |
|---|---|---|
| `sql/01_schema.sql` | 8 tables, constraints, indexes | A |
| `sql/02_triggers_and_draw.sql` | 5 triggers, `sp_seed_entries`, `sp_make_knockout_draw` | B |
| `sql/03_procedures.sql` | `sp_register_team`, `sp_withdraw_team`, `sp_schedule_match`, `sp_record_result`, `sp_complete_tournament` | C |
| `sql/04_views.sql` | `v_points_table`, `v_upcoming_fixtures`, `v_top_performers` | C |
| `sql/05_sample_data.sql` | Simulated data for 7 tournaments, with dates relative to today | A |
| `sql/06_tests.sql` | One section per owner; everything is rolled back afterwards | All |
| `sql/build.sql` | Runs the files above in order (used by the setup scripts) | — |
| `docs/SRS.md` | **What** the system must do: FR/NFR list, owners, done boxes | — |
| `docs/PROJECT_GUIDE.md` | **How** to build each part, plus the report and submission checklists | — |
| `docs/MILESTONE1_REVIEW.md` | Milestone 1 fixes, with corrected SQL for every trigger and procedure | — |
| `docs/interview_transcript.md` | The tennis coach interview (Q1–Q20) | — |

Sample data and tests run only once `02`–`04` contain the procedures, because the sample data is loaded through them. Until then, `setup` builds the tables and says it skipped the rest.

## Working together

- **Pull before you start, and commit only your own files.** Each owner has separate files, so there are no merge conflicts.
- Run `setup` before every commit. Don't push a build that stops with an ERROR.
- Keep the SQL files **ASCII only**: no curly quotes and no long dashes, because Windows psql may not read them.
- Write tests with the helpers at the top of `06_tests.sql`. A rejection test must name the exact SQLSTATE it expects. That way a typo shows up as FAIL instead of a false PASS.
- When a requirement's test passes, tick its box in `docs/SRS.md` and commit with a message like `SRS: FR-21 done (T7 passes)`.
