-- =====================================================================
-- CS 341 | Multi-Sport Tournament Management System
-- 06_tests.sql : proves every rule on top of the sample data
--
-- Run with psql (setup.bat / setup.sh does this for you):
--   psql -U postgres -d tournament_db -f sql/06_tests.sql
--
-- Everything runs inside one transaction that is ROLLED BACK at the end,
-- so the sample data is never changed. The last two result sets are the
-- evidence for report section 5: one row per check, then the totals.
--
-- Each owner adds their tests to their own section (A, B, C) using the
-- two helpers:
--   CALL pg_temp.expect_error('T7a court clash', $q$ CALL sp_schedule_match(...) $q$, 'P0001');
--   CALL pg_temp.expect_ok   ('T7b other court', $q$ CALL sp_schedule_match(...) $q$);
-- expect_error passes only if the statement fails with exactly that
-- SQLSTATE, so a typo or a missing procedure shows up as FAIL, not PASS:
--   P0001 RAISE EXCEPTION (triggers and procedures)    23514 CHECK
--   23505 UNIQUE    23502 NOT NULL
--   23001 FOREIGN KEY with ON DELETE RESTRICT    23503 any other FOREIGN KEY
-- Both helpers undo the statement afterwards, so tests don't affect each other.
-- For a check that needs several steps, write a DO block that ends with
--   CALL pg_temp.ok('T17 standings updated', <true/false>, 'detail');
-- =====================================================================

\set QUIET on
\set ON_ERROR_STOP off
\set ON_ERROR_ROLLBACK on
\pset footer off
SET client_min_messages = warning;

BEGIN;

CREATE TEMP TABLE test_result (
    seq     SERIAL,
    test    TEXT,
    passed  BOOLEAN,
    detail  TEXT
);

CREATE PROCEDURE pg_temp.ok(p_test TEXT, p_passed BOOLEAN, p_detail TEXT DEFAULT NULL) AS $$
    INSERT INTO test_result (test, passed, detail) VALUES (p_test, p_passed, p_detail);
$$ LANGUAGE sql;

CREATE PROCEDURE pg_temp.expect_error(p_test TEXT, p_sql TEXT, p_sqlstate TEXT) AS $$
BEGIN
    BEGIN
        EXECUTE p_sql;
        RAISE EXCEPTION USING ERRCODE = 'ZZ001';          -- it worked, but should not have; undo it
    EXCEPTION
        WHEN SQLSTATE 'ZZ001' THEN
            CALL pg_temp.ok(p_test, FALSE, 'was accepted, expected error ' || p_sqlstate);
            RETURN;
        WHEN OTHERS THEN
            CALL pg_temp.ok(p_test, SQLSTATE = p_sqlstate, SQLSTATE || ': ' || SQLERRM);
            RETURN;
    END;
END;
$$ LANGUAGE plpgsql;

CREATE PROCEDURE pg_temp.expect_ok(p_test TEXT, p_sql TEXT) AS $$
BEGIN
    BEGIN
        EXECUTE p_sql;
        RAISE EXCEPTION USING ERRCODE = 'ZZ002';          -- it worked; undo it so later tests see the original data
    EXCEPTION
        WHEN SQLSTATE 'ZZ002' THEN
            CALL pg_temp.ok(p_test, TRUE, 'accepted');
            RETURN;
        WHEN OTHERS THEN
            CALL pg_temp.ok(p_test, FALSE, SQLSTATE || ': ' || SQLERRM);
            RETURN;
    END;
END;
$$ LANGUAGE plpgsql;


-- =====================================================================
-- A: tables, constraints and sample data
-- =====================================================================

-- T2 Unique jersey number within an entry; tennis players have none
CALL pg_temp.expect_error('T2a duplicate jersey in one team is rejected',
    $q$ INSERT INTO player (team_id, name, dob, position, jersey_no)
        VALUES (1, 'Test Player', '2000-01-01', 'Forward', 9) $q$, '23505');
CALL pg_temp.expect_ok('T2b two players without a jersey number in one entry',
    $q$ INSERT INTO player (team_id, name, dob, position, jersey_no)
        VALUES (1, 'Test Player A', '2000-01-01', 'Forward', NULL),
               (1, 'Test Player B', '2000-01-01', 'Forward', NULL) $q$);
CALL pg_temp.expect_error('T2c jersey number outside 0-99 is rejected',
    $q$ INSERT INTO player (team_id, name, dob, position, jersey_no)
        VALUES (1, 'Test Player', '2000-01-01', 'Forward', 100) $q$, '23514');

-- T21 Budget (Q4): prize money comes out of the sponsorship budget
CALL pg_temp.expect_error('T21a prize money above the budget is rejected',
    $q$ INSERT INTO tournament (sport_id, name, start_date, end_date, sponsorship_budget, prize_money)
        VALUES (1, 'Test Cup', CURRENT_DATE, CURRENT_DATE + 1, 100000, 100001) $q$, '23514');
CALL pg_temp.expect_ok('T21b prize money equal to the budget is accepted',
    $q$ INSERT INTO tournament (sport_id, name, start_date, end_date, sponsorship_budget, prize_money)
        VALUES (1, 'Test Cup', CURRENT_DATE, CURRENT_DATE + 1, 100000, 100000) $q$);
CALL pg_temp.expect_error('T21c end date before start date is rejected',
    $q$ INSERT INTO tournament (sport_id, name, start_date, end_date)
        VALUES (1, 'Test Cup', CURRENT_DATE, CURRENT_DATE - 1) $q$, '23514');

-- T23 Foreign keys: history cannot be deleted from under the data
CALL pg_temp.expect_error('T23a delete a venue that has matches',
    $q$ DELETE FROM venue WHERE name = 'IBA Tennis Courts' $q$, '23001');
CALL pg_temp.expect_error('T23b delete a player who has statistics',
    $q$ DELETE FROM player WHERE name = 'Usman Tariq' $q$, '23001');
CALL pg_temp.expect_error('T23c delete an entry that has matches',
    $q$ DELETE FROM team WHERE name = 'Clifton United' $q$, '23001');
CALL pg_temp.expect_error('T23d delete a discipline that is in use',
    $q$ DELETE FROM sport WHERE name = 'Tennis Doubles' $q$, '23001');
DO $$
DECLARE
    v_gone BOOLEAN;
BEGIN
    INSERT INTO venue (name, city, capacity) VALUES ('Test Ground', 'Karachi', 100);
    DELETE FROM venue WHERE name = 'Test Ground';
    v_gone := NOT EXISTS (SELECT 1 FROM venue WHERE name = 'Test Ground');   -- CALL arguments can't hold subqueries
    CALL pg_temp.ok('T23e delete an unused venue', v_gone, 'accepted');
EXCEPTION WHEN OTHERS THEN
    CALL pg_temp.ok('T23e delete an unused venue', FALSE, SQLSTATE || ': ' || SQLERRM);
END $$;

-- T24 Domain rules held by CHECK and UNIQUE constraints
CALL pg_temp.expect_error('T24a unknown court surface (Q13)',
    $q$ INSERT INTO venue (name, city, capacity, surface) VALUES ('Test Ground', 'Karachi', 100, 'carpet') $q$, '23514');
CALL pg_temp.expect_error('T24b venue with 0 courts',
    $q$ INSERT INTO venue (name, city, capacity, courts) VALUES ('Test Ground', 'Karachi', 100, 0) $q$, '23514');
CALL pg_temp.expect_error('T24c unknown score unit',
    $q$ INSERT INTO sport (name, max_roster, score_unit) VALUES ('Rugby', 23, 'tries') $q$, '23514');
CALL pg_temp.expect_error('T24d match duration over 600 minutes',
    $q$ INSERT INTO sport (name, max_roster, match_duration_minutes) VALUES ('Test Sport', 5, 700) $q$, '23514');
CALL pg_temp.expect_error('T24e a draw worth more than a win',
    $q$ INSERT INTO sport (name, max_roster, points_win, points_draw) VALUES ('Test Sport', 5, 1, 2) $q$, '23514');
CALL pg_temp.expect_error('T24f contact email without a domain',
    $q$ INSERT INTO team (sport_id, name, city, manager_name, manager_email)
        VALUES (1, 'Test FC', 'Karachi', 'Test', 'test-at-mail') $q$, '23514');
CALL pg_temp.expect_error('T24g two entries share a contact email',
    $q$ INSERT INTO team (sport_id, name, city, manager_name, manager_email)
        VALUES (1, 'Test FC', 'Karachi', 'Test', 'ahsan@strikers.pk') $q$, '23505');
CALL pg_temp.expect_error('T24h same entry name twice in one discipline',
    $q$ INSERT INTO team (sport_id, name, city, manager_name, manager_email)
        VALUES (1, 'Lyari Lions', 'Karachi', 'Test', 'test@mail.pk') $q$, '23505');
CALL pg_temp.expect_error('T24i unknown stat type (B11)',
    $q$ INSERT INTO match_stat (match_id, player_id, stat_type, stat_value)
        VALUES (1, (SELECT player_id FROM player WHERE name = 'Usman Tariq'), 'Goals', 1) $q$, '23514');
CALL pg_temp.expect_error('T24j completing a match without an umpire (Q15)',
    $q$ UPDATE match SET status = 'completed', home_score = 1, away_score = 0 WHERE match_id = 5 $q$, '23514');
CALL pg_temp.expect_error('T24k a score on a match that is not completed',
    $q$ UPDATE match SET home_score = 1 WHERE match_id = 5 $q$, '23514');
CALL pg_temp.expect_error('T24l two entries with the same seed (Q11)',
    $q$ UPDATE tournament_team SET seed = 1 WHERE tournament_id = 4 AND team_id = 12 $q$, '23505');
CALL pg_temp.expect_error('T24m played <> won + drawn + lost',
    $q$ UPDATE tournament_team SET played = played + 1 WHERE tournament_id = 1 AND team_id = 1 $q$, '23514');
CALL pg_temp.expect_error('T24n unknown tournament format',
    $q$ INSERT INTO tournament (sport_id, name, start_date, end_date, format)
        VALUES (1, 'Test Cup', CURRENT_DATE, CURRENT_DATE, 'swiss') $q$, '23514');

-- T25 The sample data is internally consistent (review C1-C3)
INSERT INTO test_result (test, passed, detail) VALUES ('T25a no side''s player stats add up to more than its score',
    NOT EXISTS (
        SELECT 1
        FROM match m
        JOIN tournament t ON t.tournament_id = m.tournament_id
        JOIN sport s      ON s.sport_id = t.sport_id
        JOIN match_stat ms ON ms.match_id = m.match_id
        JOIN player p      ON p.player_id = ms.player_id
        WHERE (s.score_unit, ms.stat_type) IN (('goals', 'goals'), ('runs', 'runs'), ('points', 'points'),
                                               ('sets', 'sets_won'), ('rubbers', 'rubbers_won'))
        GROUP BY m.match_id, p.team_id, m.home_team_id, m.home_score, m.away_score
        HAVING SUM(ms.stat_value) > CASE WHEN p.team_id = m.home_team_id THEN m.home_score ELSE m.away_score END),
    'checked goals, runs, points, sets_won and rubbers_won');
INSERT INTO test_result (test, passed, detail) VALUES ('T25b past results and future fixtures both exist',
    EXISTS (SELECT 1 FROM match WHERE status = 'completed' AND match_datetime < LOCALTIMESTAMP)
    AND EXISTS (SELECT 1 FROM match WHERE status = 'scheduled' AND match_datetime > LOCALTIMESTAMP)
    AND NOT EXISTS (SELECT 1 FROM match WHERE status = 'scheduled' AND match_datetime < LOCALTIMESTAMP),
    'dates are relative to CURRENT_DATE');
INSERT INTO test_result (test, passed, detail) VALUES ('T25c every tournament state and both formats are present',
    (SELECT COUNT(DISTINCT status) FROM tournament) = 3 AND (SELECT COUNT(DISTINCT format) FROM tournament) = 2,
    'upcoming, ongoing, completed; knockout and round robin');
INSERT INTO test_result (test, passed, detail) VALUES ('T25d singles entries have 1 player and doubles pairs exactly 2',
    NOT EXISTS (
        SELECT 1 FROM team tm JOIN sport s ON s.sport_id = tm.sport_id
        WHERE s.name IN ('Tennis Singles', 'Tennis Doubles')
          AND (SELECT COUNT(*) FROM player p WHERE p.team_id = tm.team_id) <> s.max_roster),
    'Q12');
INSERT INTO test_result (test, passed, detail) VALUES ('T25e no entry is over its discipline''s roster limit',
    NOT EXISTS (
        SELECT 1 FROM team tm JOIN sport s ON s.sport_id = tm.sport_id
        WHERE (SELECT COUNT(*) FROM player p WHERE p.team_id = tm.team_id) > s.max_roster),
    NULL);


-- =====================================================================
-- B: triggers, seeding and the draw  (T1, T6-T14, T17-T20)
-- Test list: PROJECT_GUIDE.md section 3, Step 5. Sample-data IDs you can use:
--   doubles pair 19 (full), FAST Karachi 25 (5 of 6), men's knockout 4
--   (QF 13-16, SF 17-18 done, final 19 scheduled), women's knockout 7
--   (upcoming, 4 entries, no draw), football round robin 1 (matches 5-6
--   scheduled), doubles round robin 5, venue 5 = 4 courts, venue 6 = 3 courts.
-- =====================================================================



-- =====================================================================
-- C: registration, scheduling, results, views  (T3-T5, T15, T16, T22)
-- Same sample data; tournament 2 (cricket) is completed, tournament 7 is
-- upcoming, football allows draws, tennis and basketball do not.
-- =====================================================================



-- =====================================================================
-- Results (paste into report section 5)
-- =====================================================================
SELECT seq AS "#", CASE WHEN passed THEN 'PASS' ELSE 'FAIL' END AS result, test, detail
FROM test_result ORDER BY seq;

SELECT COUNT(*) FILTER (WHERE passed) AS passed,
       COUNT(*) FILTER (WHERE NOT passed) AS failed
FROM test_result;

ROLLBACK;
