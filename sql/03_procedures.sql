-- =====================================================================
-- CS 341 | Multi-Sport Tournament Management System
-- 03_procedures.sql : registration, scheduling and results    Owner: C
--
--   sp_register_team        enter an entry in a tournament of its own discipline
--   sp_withdraw_team        take an entry out before the start (B13)
--   sp_schedule_match       create a fixture on a court, in a round (B1)
--   sp_record_result        final score + umpire; starts the tournament (Q15, B1, B6)
--   sp_complete_tournament  close a tournament once nothing is left to play (B9)
--
-- Every rule that a direct INSERT or UPDATE could bypass is also enforced
-- by a constraint or trigger (01, 02); the procedures add the rules that
-- belong to the action itself and give clear error messages.
-- =====================================================================


-- ---------------------------------------------------------------------
-- Register an entry. Only for a tournament of the same discipline, and
-- only while it is upcoming, which stays true after fixtures have been
-- scheduled (B1) until the first result is recorded.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_register_team(p_tournament_id INT, p_team_id INT)
LANGUAGE plpgsql AS $$
DECLARE
    v_t_sport    INT;
    v_team_sport INT;
    v_status     VARCHAR(15);
BEGIN
    SELECT sport_id, status INTO v_t_sport, v_status FROM tournament WHERE tournament_id = p_tournament_id;
    SELECT sport_id INTO v_team_sport FROM team WHERE team_id = p_team_id;

    IF v_t_sport IS NULL OR v_team_sport IS NULL THEN
        RAISE EXCEPTION 'Tournament or entry not found';
    END IF;
    IF v_t_sport <> v_team_sport THEN
        RAISE EXCEPTION 'This entry is in a different discipline from the tournament';
    END IF;
    IF v_status <> 'upcoming' THEN
        RAISE EXCEPTION 'Registration is closed: the tournament is %', v_status;
    END IF;
    IF EXISTS (SELECT 1 FROM tournament_team WHERE tournament_id = p_tournament_id AND team_id = p_team_id) THEN
        RAISE EXCEPTION 'This entry is already registered in the tournament';
    END IF;

    INSERT INTO tournament_team (tournament_id, team_id) VALUES (p_tournament_id, p_team_id);
END;
$$;


-- ---------------------------------------------------------------------
-- Withdraw an entry (B13). Only before the start, and only once its
-- fixtures are cancelled, so no match is left pointing at an entry that
-- is no longer registered.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_withdraw_team(p_tournament_id INT, p_team_id INT)
LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM tournament WHERE tournament_id = p_tournament_id AND status = 'upcoming') THEN
        RAISE EXCEPTION 'Entries can only withdraw before the tournament starts';
    END IF;
    IF EXISTS (SELECT 1 FROM match
               WHERE tournament_id = p_tournament_id AND status <> 'cancelled'
                 AND p_team_id IN (home_team_id, away_team_id)) THEN
        RAISE EXCEPTION 'Cancel this entry''s fixtures before withdrawing it';
    END IF;

    DELETE FROM tournament_team WHERE tournament_id = p_tournament_id AND team_id = p_team_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Entry is not registered in this tournament';
    END IF;
END;
$$;


-- ---------------------------------------------------------------------
-- Schedule a fixture. trg_validate_match checks registration, dates,
-- court, clashes, rest periods and the format rules.
-- No status change here any more (B1): registration stays open until the
-- first result.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_schedule_match(p_tournament_id INT, p_venue_id INT, p_home INT, p_away INT,
                                   p_datetime TIMESTAMP, p_court_no INT DEFAULT 1, p_round_no INT DEFAULT 1)
LANGUAGE plpgsql AS $$
DECLARE
    v_status VARCHAR(15);
BEGIN
    SELECT status INTO v_status FROM tournament WHERE tournament_id = p_tournament_id;
    IF v_status IS NULL OR v_status IN ('completed', 'cancelled') THEN
        RAISE EXCEPTION 'Matches cannot be scheduled for this tournament';
    END IF;

    INSERT INTO match (tournament_id, venue_id, home_team_id, away_team_id, match_datetime, court_no, round_no)
    VALUES (p_tournament_id, p_venue_id, p_home, p_away, p_datetime, p_court_no, p_round_no);
END;
$$;


-- ---------------------------------------------------------------------
-- Record a result (Q15). The umpire who kept the score sheet is required.
-- A level score is refused where the discipline has no draws (tennis,
-- basketball) and in any knockout, where someone has to go through (B6).
-- trg_update_standings then updates the points table.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_record_result(p_match_id INT, p_home_score INT, p_away_score INT, p_umpire VARCHAR(100))
LANGUAGE plpgsql AS $$
DECLARE
    v_tournament_id INT;
    v_allows_draw   BOOLEAN;
    v_format        VARCHAR(12);
    v_sport         VARCHAR(50);
BEGIN
    SELECT m.tournament_id, s.allows_draw, t.format, s.name
      INTO v_tournament_id, v_allows_draw, v_format, v_sport
    FROM match m
    JOIN tournament t ON t.tournament_id = m.tournament_id
    JOIN sport s      ON s.sport_id = t.sport_id
    WHERE m.match_id = p_match_id AND m.status = 'scheduled';

    IF v_tournament_id IS NULL THEN
        RAISE EXCEPTION 'Match not found or not in scheduled state';
    END IF;
    IF p_home_score = p_away_score AND (NOT v_allows_draw OR v_format = 'knockout') THEN
        RAISE EXCEPTION 'This % match needs a winner (no draws)', v_sport;
    END IF;

    UPDATE match
    SET home_score  = p_home_score,
        away_score  = p_away_score,
        umpire_name = p_umpire,          -- the CHECK on match rejects a result without an umpire
        status      = 'completed'        -- fires trg_update_standings
    WHERE match_id = p_match_id;

    -- the first result starts the tournament (B1)
    UPDATE tournament SET status = 'ongoing'
    WHERE tournament_id = v_tournament_id AND status = 'upcoming';
END;
$$;


-- ---------------------------------------------------------------------
-- Complete a tournament (B9): only an ongoing one with nothing left to play.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_complete_tournament(p_tournament_id INT)
LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM tournament WHERE tournament_id = p_tournament_id AND status = 'ongoing') THEN
        RAISE EXCEPTION 'Only an ongoing tournament can be completed';
    END IF;
    IF EXISTS (SELECT 1 FROM match WHERE tournament_id = p_tournament_id AND status = 'scheduled') THEN
        RAISE EXCEPTION 'Tournament still has scheduled matches';
    END IF;

    UPDATE tournament SET status = 'completed' WHERE tournament_id = p_tournament_id;
END;
$$;
