-- =====================================================================
-- CS 341 | Multi-Sport Tournament Management System
-- build.sql : rebuilds tournament_db from scratch and runs the tests.
--
-- Easiest: double-click setup.bat (Windows) or run ./setup.sh.
-- By hand:  psql -U postgres -h localhost -f sql/build.sql
--
-- This drops and recreates ONLY the database called tournament_db.
-- =====================================================================
\set QUIET on
\set ON_ERROR_STOP on
SET client_min_messages = warning;

\echo '1/4  Recreating database tournament_db'
DROP DATABASE IF EXISTS tournament_db WITH (FORCE);
CREATE DATABASE tournament_db;
\c tournament_db
SET client_min_messages = warning;

\echo '2/4  Tables, triggers, procedures, views'
\ir 01_schema.sql
\ir 02_triggers_and_draw.sql
\ir 03_procedures.sql
\ir 04_views.sql

-- The sample data is loaded through the procedures, so it needs B's and C's parts.
SELECT COUNT(*) = 5 AS procs_ready
FROM pg_proc
WHERE proname IN ('sp_register_team', 'sp_schedule_match', 'sp_record_result',
                  'sp_make_knockout_draw', 'sp_complete_tournament') \gset

\if :procs_ready
    \echo '3/4  Sample data'
    \ir 05_sample_data.sql
    \echo '4/4  Tests (everything is rolled back afterwards)'
    \ir 06_tests.sql
    \echo 'Done. Database tournament_db is ready.'
\else
    \echo '3/4  Sample data SKIPPED: the procedures in 02 and 03 are not written yet.'
    \echo '     The tables are built; sample data and tests will run once they are.'
\endif
