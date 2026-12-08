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

-- T1 Roster limit (Q12): an entry never exceeds its discipline's size
CALL pg_temp.expect_error('T1a a 3rd player in a doubles pair',
    $q$ INSERT INTO player (team_id, name, dob, position) VALUES (19, 'Test Player', '2001-01-01', 'Doubles') $q$, 'P0001');
CALL pg_temp.expect_ok('T1b a 6th player in a tennis squad (FAST has 5 of 6)',
    $q$ INSERT INTO player (team_id, name, dob, position) VALUES (25, 'Test Player', '2003-01-01', 'Singles') $q$);
CALL pg_temp.expect_error('T1c a 6th and a 7th player at once: the 7th is rejected',
    $q$ INSERT INTO player (team_id, name, dob, position)
        VALUES (25, 'Test Player A', '2003-01-01', 'Singles'), (25, 'Test Player B', '2003-01-01', 'Singles') $q$, 'P0001');
CALL pg_temp.expect_error('T1d moving a player into a full pair',
    $q$ UPDATE player SET team_id = 19 WHERE name = 'Musa Lodhi' $q$, 'P0001');

-- T6, T7, T10, T8, T12: scheduling rules, on the upcoming women's knockout (tournament 7, City Clay Courts = 3 courts)
CALL sp_schedule_match(7, 6, 26, 27, (CURRENT_DATE + 4) + TIME '10:00', 1, 1);    -- setup: court 1 at 10:00
CALL pg_temp.expect_error('T6a fixture with an entry not registered in the tournament',
    $q$ CALL sp_schedule_match(7, 6, 28, 11, (CURRENT_DATE + 4) + TIME '10:00', 2, 1) $q$, 'P0001');
CALL pg_temp.expect_error('T7a same venue, same court, overlapping time',
    $q$ CALL sp_schedule_match(7, 6, 28, 29, (CURRENT_DATE + 4) + TIME '11:00', 1, 1) $q$, 'P0001');
CALL pg_temp.expect_ok('T7b same time on another court',
    $q$ CALL sp_schedule_match(7, 6, 28, 29, (CURRENT_DATE + 4) + TIME '10:00', 2, 1) $q$);
CALL pg_temp.expect_ok('T7c same court once the first match is over (90 min)',
    $q$ CALL sp_schedule_match(7, 6, 28, 29, (CURRENT_DATE + 4) + TIME '11:30', 1, 1) $q$);
CALL pg_temp.expect_error('T7d a court the venue does not have',
    $q$ CALL sp_schedule_match(7, 6, 28, 29, (CURRENT_DATE + 4) + TIME '10:00', 4, 1) $q$, 'P0001');
CALL pg_temp.expect_error('T10a fixture after the tournament end date',
    $q$ CALL sp_schedule_match(7, 6, 28, 29, (CURRENT_DATE + 20) + TIME '10:00', 1, 1) $q$, 'P0001');
CALL pg_temp.expect_error('T8a same entry twice on one day (Q14)',
    $q$ CALL sp_schedule_match(7, 6, 26, 28, (CURRENT_DATE + 4) + TIME '17:00', 2, 2) $q$, 'P0001');
CALL pg_temp.expect_ok('T8b same entry the next day',
    $q$ CALL sp_schedule_match(7, 6, 26, 28, (CURRENT_DATE + 5) + TIME '10:00', 2, 2) $q$);
CALL pg_temp.expect_error('T12a an entry twice in the same knockout round',
    $q$ CALL sp_schedule_match(7, 6, 26, 28, (CURRENT_DATE + 5) + TIME '10:00', 2, 1) $q$, 'P0001');
DELETE FROM match WHERE tournament_id = 7;                                          -- undo the setup

-- T12 Knockout (Q8): losers are out, winners go on
CALL pg_temp.expect_error('T12b a beaten entry scheduled again (Faraz lost QF1)',
    $q$ CALL sp_schedule_match(4, 5, 17, 13, (CURRENT_DATE + 3) + TIME '10:00', 2, 4) $q$, 'P0001');
CALL pg_temp.expect_ok('T12c the two semi-final winners: the final is rescheduled',
    $q$ UPDATE match SET match_datetime = (CURRENT_DATE + 3) + TIME '10:00', court_no = 2 WHERE match_id = 19 $q$);

-- T11 Round robin (Q9): each pair meets once
CALL pg_temp.expect_error('T11a a pair that already has a fixture, home and away swapped',
    $q$ CALL sp_schedule_match(1, 2, 4, 1, (CURRENT_DATE + 8) + TIME '18:00') $q$, 'P0001');

-- T9 Rest period (Q14) across tournaments, and T11b a new round-robin pairing.
-- Usman Khalid (entry 14) plays the men's final at CURRENT_DATE + 2, 16:00, for 90 minutes,
-- so in another event he can't start again before 19:00.
DO $$
DECLARE
    v_tid INT;
BEGIN
    INSERT INTO tournament (sport_id, name, start_date, end_date)
    VALUES (4, 'Test Singles Round Robin', CURRENT_DATE + 1, CURRENT_DATE + 3)
    RETURNING tournament_id INTO v_tid;
    CALL sp_register_team(v_tid, 14);
    CALL sp_register_team(v_tid, 11);
    CALL sp_register_team(v_tid, 12);
    CALL pg_temp.expect_error('T9a another event before the rest period is over',
        format($q$ CALL sp_schedule_match(%s, 6, 14, 11, (CURRENT_DATE + 2) + TIME '17:30') $q$, v_tid), 'P0001');
    CALL pg_temp.expect_ok('T9b another event after the rest period',
        format($q$ CALL sp_schedule_match(%s, 6, 14, 11, (CURRENT_DATE + 2) + TIME '19:00') $q$, v_tid));
    CALL pg_temp.expect_ok('T11b a new round-robin pairing',
        format($q$ CALL sp_schedule_match(%s, 6, 11, 12, (CURRENT_DATE + 1) + TIME '10:00', 2) $q$, v_tid));   -- court 2: court 1 has the doubles
    DELETE FROM tournament WHERE tournament_id = v_tid;
END $$;

-- T13 Seeding (Q11) and T14 the draw (Q9, Q11), on the women's singles
CALL pg_temp.expect_error('T13a seeding a tournament that has started',
    $q$ CALL sp_seed_entries(4) $q$, 'P0001');
CALL pg_temp.expect_error('T14a a draw for a round-robin tournament',
    $q$ CALL sp_make_knockout_draw(5, 6, (CURRENT_DATE + 4) + TIME '10:00') $q$, 'P0001');
DO $$
DECLARE
    v_tid INT;
BEGIN
    INSERT INTO tournament (sport_id, name, start_date, end_date, format)
    VALUES (4, 'Test Knockout', CURRENT_DATE + 3, CURRENT_DATE + 8, 'knockout')
    RETURNING tournament_id INTO v_tid;
    CALL sp_register_team(v_tid, 26);
    CALL sp_register_team(v_tid, 27);
    CALL sp_register_team(v_tid, 28);
    CALL pg_temp.expect_error('T14b a draw with 3 entries (not 4, 8, 16 ...)',
        format($q$ CALL sp_make_knockout_draw(%s, 6, (CURRENT_DATE + 4) + TIME '10:00') $q$, v_tid), 'P0001');
    DELETE FROM tournament WHERE tournament_id = v_tid;
END $$;

CALL sp_make_knockout_draw(7, 6, (CURRENT_DATE + 4) + TIME '10:00');
DO $$
DECLARE
    v_seeds_ok BOOLEAN;
    v_draw_ok  BOOLEAN;
BEGIN
    -- rankings: Mahnoor 1, Ayesha 3, Sana 7, Zoya unranked
    SELECT bool_and(seed = CASE team_id WHEN 27 THEN 1 WHEN 26 THEN 2 WHEN 28 THEN 3 WHEN 29 THEN 4 END)
      INTO v_seeds_ok FROM tournament_team WHERE tournament_id = 7;
    CALL pg_temp.ok('T13b seeds follow the rankings, unranked last', v_seeds_ok, 'Mahnoor 1, Ayesha 2, Sana 3, Zoya 4');

    -- 1 v 4 on court 1 and 2 v 3 on court 2, both at 10:00
    SELECT COUNT(*) = 2
           AND bool_and((home_team_id, away_team_id, court_no) IN ((27, 29, 1), (26, 28, 2)))
           AND bool_and(match_datetime = (CURRENT_DATE + 4) + TIME '10:00' AND round_no = 1)
      INTO v_draw_ok FROM match WHERE tournament_id = 7;
    CALL pg_temp.ok('T14c 4 entries give 1v4 and 2v3, side by side on courts 1-2', v_draw_ok, NULL);
END $$;
CALL pg_temp.expect_error('T14d a second draw for the same tournament',
    $q$ CALL sp_make_knockout_draw(7, 6, (CURRENT_DATE + 5) + TIME '10:00') $q$, 'P0001');
DELETE FROM match WHERE tournament_id = 7;
UPDATE tournament_team SET seed = NULL WHERE tournament_id = 7;

-- T17 Standings are updated by the trigger, using each discipline's points
DO $$
DECLARE
    v_ko_ok   BOOLEAN;
    v_draw_ok BOOLEAN;
BEGIN
    BEGIN
        CALL sp_record_result(19, 2, 1, 'Saima Akhtar');      -- men's final: Usman Khalid d. Ali Haider (2 pts a win)
        SELECT bool_and(CASE team_id
                          WHEN 14 THEN (played, won, lost, points) = (3, 3, 0, 6)
                          WHEN 12 THEN (played, won, lost, points) = (3, 2, 1, 4) END)
          INTO v_ko_ok FROM tournament_team WHERE tournament_id = 4 AND team_id IN (12, 14);
        CALL sp_record_result(5, 1, 1, 'Asif Iqbal');         -- football: Strikers 1-1 Defence (1 pt a draw)
        SELECT bool_and(CASE team_id
                          WHEN 1 THEN (played, drawn, points) = (3, 1, 4)
                          WHEN 4 THEN (played, drawn, points) = (3, 2, 2) END)
          INTO v_draw_ok FROM tournament_team WHERE tournament_id = 1 AND team_id IN (1, 4);
        RAISE EXCEPTION USING ERRCODE = 'ZZ003';              -- undo the two results
    EXCEPTION WHEN SQLSTATE 'ZZ003' THEN NULL;
    END;
    CALL pg_temp.ok('T17a a win updates played, won, lost and points for both entries', COALESCE(v_ko_ok, FALSE), 'men''s final');
    CALL pg_temp.ok('T17b a draw gives both entries the draw points', COALESCE(v_draw_ok, FALSE), 'football 1-1');
END $$;

-- T18 A completed match is final (Q16)
CALL pg_temp.expect_error('T18a editing a completed match',
    $q$ UPDATE match SET home_score = 3 WHERE match_id = 1 $q$, 'P0001');
CALL pg_temp.expect_error('T18b deleting a completed match',
    $q$ DELETE FROM match WHERE match_id = 1 $q$, 'P0001');
CALL pg_temp.expect_error('T18c cancelling a completed match',
    $q$ UPDATE match SET status = 'cancelled' WHERE match_id = 1 $q$, 'P0001');
DO $$
DECLARE
    v_rows INT;
BEGIN
    BEGIN
        DELETE FROM match WHERE match_id = 5;                  -- a scheduled match
        GET DIAGNOSTICS v_rows = ROW_COUNT;
        RAISE EXCEPTION USING ERRCODE = 'ZZ003';
    EXCEPTION WHEN SQLSTATE 'ZZ003' THEN NULL;
    END;
    CALL pg_temp.ok('T18d a scheduled match can still be deleted (RETURN OLD, B2)', v_rows = 1,
                    v_rows || ' row(s) deleted');
END $$;

-- T19 A match can't be inserted as already played (B3)
CALL pg_temp.expect_error('T19 inserting a match as completed, bypassing the standings',
    $q$ INSERT INTO match (tournament_id, venue_id, home_team_id, away_team_id, match_datetime,
                           home_score, away_score, umpire_name, status)
        VALUES (1, 2, 1, 4, (CURRENT_DATE + 9) + TIME '18:00', 3, 0, 'Test', 'completed') $q$, 'P0001');

-- T20 Statistics (B11)
CALL pg_temp.expect_error('T20a a stat for a player who was not in the match',
    $q$ INSERT INTO match_stat (match_id, player_id, stat_type, stat_value)
        VALUES (1, (SELECT player_id FROM player WHERE name = 'Babar Hashmi'), 'goals', 1) $q$, 'P0001');
CALL pg_temp.expect_error('T20b a stat for a match not yet played',
    $q$ INSERT INTO match_stat (match_id, player_id, stat_type, stat_value)
        VALUES (5, (SELECT player_id FROM player WHERE name = 'Usman Tariq'), 'goals', 1) $q$, 'P0001');
CALL pg_temp.expect_ok('T20c a valid stat on a completed match',
    $q$ INSERT INTO match_stat (match_id, player_id, stat_type, stat_value)
        VALUES (1, (SELECT player_id FROM player WHERE name = 'Hasnain Raza'), 'assists', 1) $q$);



-- =====================================================================
-- C: registration, scheduling, results, views  (T3-T5, T15, T16, T22)
-- Same sample data; tournament 2 (cricket) is completed, tournament 7 is
-- upcoming, football allows draws, tennis and basketball do not.
-- =====================================================================

-- T3 Same discipline only
CALL pg_temp.expect_error('T3a a doubles pair into a singles tournament',
    $q$ CALL sp_register_team(7, 19) $q$, 'P0001');
CALL pg_temp.expect_ok('T3b a singles entry into a singles tournament',
    $q$ CALL sp_register_team(7, 11) $q$);
CALL pg_temp.expect_error('T3c registering the same entry twice',
    $q$ CALL sp_register_team(7, 26) $q$, 'P0001');

-- T4 Registration window (B1): open until the first result, even after fixtures exist
CALL pg_temp.expect_error('T4a registering in an ongoing tournament',
    $q$ CALL sp_register_team(4, 26) $q$, 'P0001');
CALL sp_schedule_match(7, 6, 26, 27, (CURRENT_DATE + 4) + TIME '10:00', 1, 1);    -- setup: a fixture in tournament 7
CALL pg_temp.expect_ok('T4b registering after a fixture has been scheduled (B1)',
    $q$ CALL sp_register_team(7, 11) $q$);

-- T5 Withdrawing (B13)
CALL pg_temp.expect_error('T5a withdrawing an entry that has a fixture',
    $q$ CALL sp_withdraw_team(7, 26) $q$, 'P0001');
CALL pg_temp.expect_ok('T5b withdrawing an entry with no fixtures',
    $q$ CALL sp_withdraw_team(7, 29) $q$);
CALL pg_temp.expect_error('T5c withdrawing from a tournament that has started',
    $q$ CALL sp_withdraw_team(4, 17) $q$, 'P0001');
CALL pg_temp.expect_error('T5d withdrawing an entry that is not registered',
    $q$ CALL sp_withdraw_team(7, 11) $q$, 'P0001');
DELETE FROM match WHERE tournament_id = 7;                                          -- undo the setup

-- T15 No draws where a winner is needed (Q8, B6)
CALL pg_temp.expect_error('T15a a tennis knockout final ending level',
    $q$ CALL sp_record_result(19, 1, 1, 'Saima Akhtar') $q$, 'P0001');
CALL pg_temp.expect_error('T15b a basketball game ending level',
    $q$ CALL sp_record_result(11, 80, 80, 'Nasir Hussain') $q$, 'P0001');
CALL pg_temp.expect_ok('T15c a football round-robin draw',
    $q$ CALL sp_record_result(5, 1, 1, 'Asif Iqbal') $q$);
CALL pg_temp.expect_error('T15d recording a result twice',
    $q$ CALL sp_record_result(1, 3, 0, 'Asif Iqbal') $q$, 'P0001');

-- T16 Every result names the umpire (Q15)
CALL pg_temp.expect_error('T16a a result without an umpire',
    $q$ CALL sp_record_result(5, 2, 0, NULL) $q$, '23514');
CALL pg_temp.expect_ok('T16b a result with an umpire',
    $q$ CALL sp_record_result(5, 2, 0, 'Asif Iqbal') $q$);

-- T22 Completing a tournament (B9), and the first result starting one (B1)
CALL pg_temp.expect_error('T22a completing while fixtures are still scheduled',
    $q$ CALL sp_complete_tournament(1) $q$, 'P0001');
CALL pg_temp.expect_error('T22b completing a tournament that has not started',
    $q$ CALL sp_complete_tournament(7) $q$, 'P0001');
DO $$
DECLARE
    v_status VARCHAR(15);
BEGIN
    BEGIN
        CALL sp_record_result(19, 2, 1, 'Saima Akhtar');      -- the men's final, the last match of tournament 4
        CALL sp_complete_tournament(4);
        SELECT status INTO v_status FROM tournament WHERE tournament_id = 4;
        RAISE EXCEPTION USING ERRCODE = 'ZZ003';              -- undo
    EXCEPTION WHEN SQLSTATE 'ZZ003' THEN NULL;
    END;
    CALL pg_temp.ok('T22c completing after the last result', v_status = 'completed', 'tournament 4 is ' || v_status);
END $$;
DO $$
DECLARE
    v_before VARCHAR(15);
    v_after  VARCHAR(15);
    v_match  INT;
BEGIN
    BEGIN
        CALL sp_make_knockout_draw(7, 6, (CURRENT_DATE + 4) + TIME '10:00');
        SELECT status INTO v_before FROM tournament WHERE tournament_id = 7;
        SELECT MIN(match_id) INTO v_match FROM match WHERE tournament_id = 7;   -- CALL arguments can't hold subqueries
        CALL sp_record_result(v_match, 2, 0, 'Farah Naz');
        SELECT status INTO v_after FROM tournament WHERE tournament_id = 7;
        RAISE EXCEPTION USING ERRCODE = 'ZZ003';              -- undo
    EXCEPTION WHEN SQLSTATE 'ZZ003' THEN NULL;
    END;
    CALL pg_temp.ok('T22d scheduling keeps a tournament upcoming; the first result makes it ongoing',
                    v_before = 'upcoming' AND v_after = 'ongoing', v_before || ' -> ' || v_after);
END $$;

-- Views (FR-36, FR-37, FR-39)
INSERT INTO test_result (test, passed, detail) VALUES ('V1 v_upcoming_fixtures lists only future scheduled matches',
    (SELECT COUNT(*) FROM v_upcoming_fixtures)
      = (SELECT COUNT(*) FROM match WHERE status = 'scheduled' AND match_datetime >= LOCALTIMESTAMP)
    AND NOT EXISTS (SELECT 1 FROM v_upcoming_fixtures WHERE match_datetime < LOCALTIMESTAMP),
    (SELECT COUNT(*) FROM v_upcoming_fixtures) || ' fixtures');
INSERT INTO test_result (test, passed, detail) VALUES ('V2 v_points_table ranks the T20 Cup winner first',
    (SELECT team FROM v_points_table WHERE tournament_id = 2 AND position = 1) = 'Seaview Riders',
    'Seaview Riders: 2 wins, 4 points');
INSERT INTO test_result (test, passed, detail) VALUES ('V3 v_top_performers totals runs across matches',
    (SELECT total FROM v_top_performers WHERE tournament_id = 2 AND stat_type = 'runs' AND player = 'Babar Hashmi') = 130,
    'Babar Hashmi 78 + 52 = 130');



-- =====================================================================
-- Results (paste into report section 5)
-- =====================================================================
SELECT seq AS "#", CASE WHEN passed THEN 'PASS' ELSE 'FAIL' END AS result, test, detail
FROM test_result ORDER BY seq;

SELECT COUNT(*) FILTER (WHERE passed) AS passed,
       COUNT(*) FILTER (WHERE NOT passed) AS failed
FROM test_result;

ROLLBACK;
