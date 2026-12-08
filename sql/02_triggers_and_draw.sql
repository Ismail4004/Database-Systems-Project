-- =====================================================================
-- CS 341 | Multi-Sport Tournament Management System
-- 02_triggers_and_draw.sql : triggers, seeding and the draw   Owner: B
--
--   trg_roster_limit            entry size per discipline; safe under concurrency (Q12, B7)
--   trg_validate_match          every scheduling rule (Q8, Q9, Q14; B3, B5, B10)
--   trg_a_lock_completed_match  results are final (Q16; B2)
--   trg_update_standings        points table maintained automatically (B4)
--   trg_validate_match_stat     stats only for players in a completed match (B11)
--   sp_seed_entries             seeds from rankings (Q11)
--   sp_make_knockout_draw       first knockout round, spread over courts (Q5, Q7, Q9, Q11)
--
-- Trigger order: PostgreSQL fires triggers on the same event in
-- alphabetical order, so trg_a_lock_completed_match runs before any other
-- BEFORE UPDATE trigger on match.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Roster limit: an entry never has more players than its discipline
--    allows (1 for singles, 2 for a doubles pair, 6 for a tennis squad...).
--    Also fires when a player is moved to another entry.
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_check_roster_limit() RETURNS TRIGGER AS $$
DECLARE
    v_max   INT;
    v_count INT;
BEGIN
    -- FOR UPDATE locks the entry's row, so two concurrent inserts for the
    -- same entry run one after the other and cannot both see "one place left".
    SELECT s.max_roster INTO v_max
    FROM team t JOIN sport s ON s.sport_id = t.sport_id
    WHERE t.team_id = NEW.team_id
    FOR UPDATE OF t;

    SELECT COUNT(*) INTO v_count
    FROM player
    WHERE team_id = NEW.team_id
      AND player_id <> NEW.player_id;      -- on UPDATE, don't count the player being moved

    IF v_count >= v_max THEN
        RAISE EXCEPTION 'Entry full: this entry already has the maximum of % player(s)', v_max;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_roster_limit
BEFORE INSERT OR UPDATE OF team_id ON player
FOR EACH ROW EXECUTE FUNCTION fn_check_roster_limit();


-- ---------------------------------------------------------------------
-- 2. Scheduling rules, checked on every new or rescheduled match.
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_validate_match() RETURNS TRIGGER AS $$
DECLARE
    v_start    DATE;
    v_end      DATE;
    v_format   VARCHAR(12);
    v_duration INT;
    v_courts   INT;
BEGIN
    SELECT t.start_date, t.end_date, t.format, s.match_duration_minutes
      INTO v_start, v_end, v_format, v_duration
    FROM tournament t JOIN sport s ON s.sport_id = t.sport_id
    WHERE t.tournament_id = NEW.tournament_id;

    -- B3: a new match always starts as scheduled, with no score.
    -- Results go through sp_record_result, which fires the standings trigger.
    IF TG_OP = 'INSERT' AND (NEW.status <> 'scheduled'
                             OR NEW.home_score IS NOT NULL OR NEW.away_score IS NOT NULL) THEN
        RAISE EXCEPTION 'A new match must be scheduled without a score; use sp_record_result';
    END IF;

    -- Both entries must be registered in this tournament
    IF NOT EXISTS (SELECT 1 FROM tournament_team WHERE tournament_id = NEW.tournament_id AND team_id = NEW.home_team_id)
       OR NOT EXISTS (SELECT 1 FROM tournament_team WHERE tournament_id = NEW.tournament_id AND team_id = NEW.away_team_id) THEN
        RAISE EXCEPTION 'Both entries must be registered in the tournament';
    END IF;

    -- B10: inside the tournament's dates
    IF NEW.match_datetime::date NOT BETWEEN v_start AND v_end THEN
        RAISE EXCEPTION 'Match date must be between % and %', v_start, v_end;
    END IF;

    -- B5: the court must exist at this venue ...
    SELECT courts INTO v_courts FROM venue WHERE venue_id = NEW.venue_id;
    IF NEW.court_no > v_courts THEN
        RAISE EXCEPTION 'This venue only has % court(s)', v_courts;
    END IF;

    -- ... and be free: no overlap on the same court, each match using its own discipline's length
    IF EXISTS (
        SELECT 1
        FROM match m
        JOIN tournament t2 ON t2.tournament_id = m.tournament_id
        JOIN sport s2      ON s2.sport_id = t2.sport_id
        WHERE m.venue_id = NEW.venue_id
          AND m.court_no = NEW.court_no
          AND m.status <> 'cancelled'
          AND m.match_id IS DISTINCT FROM NEW.match_id
          AND m.match_datetime < NEW.match_datetime + make_interval(mins => v_duration)
          AND NEW.match_datetime < m.match_datetime + make_interval(mins => s2.match_duration_minutes)
    ) THEN
        RAISE EXCEPTION 'Court % at this venue is already booked at that time', NEW.court_no;
    END IF;

    -- Q14: at most one match per entry per day within a tournament (event)
    IF EXISTS (
        SELECT 1 FROM match m
        WHERE m.tournament_id = NEW.tournament_id
          AND m.status <> 'cancelled'
          AND m.match_id IS DISTINCT FROM NEW.match_id
          AND m.match_datetime::date = NEW.match_datetime::date
          AND (m.home_team_id IN (NEW.home_team_id, NEW.away_team_id)
               OR m.away_team_id IN (NEW.home_team_id, NEW.away_team_id))
    ) THEN
        RAISE EXCEPTION 'An entry plays at most one match per day in a tournament';
    END IF;

    -- Q14: across tournaments, rest at least as long as the match itself.
    -- Each match blocks its entries for 2 x its length (play + recovery),
    -- which also rules out simple overlaps.
    IF EXISTS (
        SELECT 1
        FROM match m
        JOIN tournament t2 ON t2.tournament_id = m.tournament_id
        JOIN sport s2      ON s2.sport_id = t2.sport_id
        WHERE m.status <> 'cancelled'
          AND m.match_id IS DISTINCT FROM NEW.match_id
          AND (m.home_team_id IN (NEW.home_team_id, NEW.away_team_id)
               OR m.away_team_id IN (NEW.home_team_id, NEW.away_team_id))
          AND m.match_datetime < NEW.match_datetime + make_interval(mins => 2 * v_duration)
          AND NEW.match_datetime < m.match_datetime + make_interval(mins => 2 * s2.match_duration_minutes)
    ) THEN
        RAISE EXCEPTION 'An entry needs a rest period as long as its previous match before playing again';
    END IF;

    -- Q9: in a round robin, each pair of entries meets once
    IF v_format = 'round_robin' AND EXISTS (
        SELECT 1 FROM match m
        WHERE m.tournament_id = NEW.tournament_id
          AND m.status <> 'cancelled'
          AND m.match_id IS DISTINCT FROM NEW.match_id
          AND LEAST(m.home_team_id, m.away_team_id)    = LEAST(NEW.home_team_id, NEW.away_team_id)
          AND GREATEST(m.home_team_id, m.away_team_id) = GREATEST(NEW.home_team_id, NEW.away_team_id)
    ) THEN
        RAISE EXCEPTION 'In a round robin each pair of entries meets only once';
    END IF;

    -- Q8: in a knockout, losers are eliminated and each entry plays once per round
    IF v_format = 'knockout' THEN
        IF EXISTS (
            SELECT 1 FROM match m
            WHERE m.tournament_id = NEW.tournament_id
              AND m.status = 'completed'
              AND ((m.home_team_id IN (NEW.home_team_id, NEW.away_team_id) AND m.home_score < m.away_score)
                OR (m.away_team_id IN (NEW.home_team_id, NEW.away_team_id) AND m.away_score < m.home_score))
        ) THEN
            RAISE EXCEPTION 'An entry that has lost in a knockout tournament is eliminated';
        END IF;

        IF EXISTS (
            SELECT 1 FROM match m
            WHERE m.tournament_id = NEW.tournament_id
              AND m.round_no = NEW.round_no
              AND m.status <> 'cancelled'
              AND m.match_id IS DISTINCT FROM NEW.match_id
              AND (m.home_team_id IN (NEW.home_team_id, NEW.away_team_id)
                   OR m.away_team_id IN (NEW.home_team_id, NEW.away_team_id))
        ) THEN
            RAISE EXCEPTION 'An entry plays only once per knockout round';
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Fires on INSERT and when a match is rescheduled (not on recording a result
-- or cancelling, which don't touch these columns).
CREATE TRIGGER trg_validate_match
BEFORE INSERT OR UPDATE OF tournament_id, venue_id, court_no, round_no,
                           home_team_id, away_team_id, match_datetime ON match
FOR EACH ROW EXECUTE FUNCTION fn_validate_match();


-- ---------------------------------------------------------------------
-- 3. A completed match is final: it can't be edited or deleted (Q16).
--    Without this, deleting a completed match would leave its points in
--    the standings (B2).
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_lock_completed_match() RETURNS TRIGGER AS $$
BEGIN
    IF OLD.status = 'completed' THEN
        RAISE EXCEPTION 'A completed match cannot be modified or deleted';
    END IF;
    IF TG_OP = 'DELETE' THEN
        RETURN OLD;     -- NEW is NULL in a DELETE trigger; returning it would silently cancel every delete
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_a_lock_completed_match
BEFORE UPDATE OR DELETE ON match
FOR EACH ROW EXECUTE FUNCTION fn_lock_completed_match();


-- ---------------------------------------------------------------------
-- 4. Standings: when a match becomes completed, update both entries'
--    played / won / drawn / lost / points using the discipline's rules.
--    AFTER trigger, because it changes another table (B4).
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_update_standings() RETURNS TRIGGER AS $$
DECLARE
    v_win      INT;
    v_draw     INT;
    v_loss     INT;
    v_home_pts INT;
    v_away_pts INT;
    v_home_w INT := 0; v_home_d INT := 0; v_home_l INT := 0;
    v_away_w INT := 0; v_away_d INT := 0; v_away_l INT := 0;
BEGIN
    SELECT s.points_win, s.points_draw, s.points_loss INTO v_win, v_draw, v_loss
    FROM tournament t JOIN sport s ON s.sport_id = t.sport_id
    WHERE t.tournament_id = NEW.tournament_id;

    IF NEW.home_score > NEW.away_score THEN
        v_home_w := 1; v_away_l := 1; v_home_pts := v_win;  v_away_pts := v_loss;
    ELSIF NEW.home_score < NEW.away_score THEN
        v_away_w := 1; v_home_l := 1; v_away_pts := v_win;  v_home_pts := v_loss;
    ELSE
        v_home_d := 1; v_away_d := 1; v_home_pts := v_draw; v_away_pts := v_draw;
    END IF;

    UPDATE tournament_team
    SET played = played + 1, won = won + v_home_w, drawn = drawn + v_home_d,
        lost = lost + v_home_l, points = points + v_home_pts
    WHERE tournament_id = NEW.tournament_id AND team_id = NEW.home_team_id;

    UPDATE tournament_team
    SET played = played + 1, won = won + v_away_w, drawn = drawn + v_away_d,
        lost = lost + v_away_l, points = points + v_away_pts
    WHERE tournament_id = NEW.tournament_id AND team_id = NEW.away_team_id;

    RETURN NULL;        -- return value of an AFTER trigger is ignored
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_standings
AFTER UPDATE OF status ON match
FOR EACH ROW
WHEN (OLD.status <> 'completed' AND NEW.status = 'completed')
EXECUTE FUNCTION fn_update_standings();


-- ---------------------------------------------------------------------
-- 5. Player stats: only for a completed match, and only for a player of
--    one of the two entries in it (B11).
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_validate_match_stat() RETURNS TRIGGER AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM match WHERE match_id = NEW.match_id AND status = 'completed') THEN
        RAISE EXCEPTION 'Stats can only be recorded for a completed match';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM match m JOIN player p ON p.team_id IN (m.home_team_id, m.away_team_id)
        WHERE m.match_id = NEW.match_id AND p.player_id = NEW.player_id
    ) THEN
        RAISE EXCEPTION 'Player does not belong to either entry in this match';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_match_stat
BEFORE INSERT OR UPDATE ON match_stat
FOR EACH ROW EXECUTE FUNCTION fn_validate_match_stat();


-- ---------------------------------------------------------------------
-- 6. Seeding (Q11): draws follow rankings. Each entry is seeded by its
--    best-ranked player; unranked entries go last.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_seed_entries(p_tournament_id INT)
LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM tournament WHERE tournament_id = p_tournament_id AND status = 'upcoming') THEN
        RAISE EXCEPTION 'Seeds can only be set before the tournament starts';
    END IF;

    -- clear first, so re-seeding never collides with UNIQUE (tournament_id, seed)
    UPDATE tournament_team SET seed = NULL WHERE tournament_id = p_tournament_id;

    UPDATE tournament_team tt
    SET seed = r.seed
    FROM (SELECT tt2.team_id,
                 ROW_NUMBER() OVER (ORDER BY MIN(p.ranking) NULLS LAST, tt2.team_id) AS seed
          FROM tournament_team tt2
          LEFT JOIN player p ON p.team_id = tt2.team_id
          WHERE tt2.tournament_id = p_tournament_id
          GROUP BY tt2.team_id) r
    WHERE tt.tournament_id = p_tournament_id
      AND tt.team_id = r.team_id;
END;
$$;


-- ---------------------------------------------------------------------
-- 7. Knockout draw: round 1 pairs seed 1 v last, 2 v second-last, ...
--    Matches fill the venue's courts, then move to the next time slot.
--    Q9: if the entries can't make a clean draw (4, 8, 16 ...), the
--    organizer uses round robin instead.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_make_knockout_draw(p_tournament_id INT, p_venue_id INT, p_start TIMESTAMP)
LANGUAGE plpgsql AS $$
DECLARE
    v_entries  INT;
    v_courts   INT;
    v_duration INT;
    v_home     INT;
    v_away     INT;
    i          INT;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM tournament
                   WHERE tournament_id = p_tournament_id AND format = 'knockout' AND status = 'upcoming') THEN
        RAISE EXCEPTION 'Only an upcoming knockout tournament can be drawn';
    END IF;
    IF EXISTS (SELECT 1 FROM match WHERE tournament_id = p_tournament_id AND status <> 'cancelled') THEN
        RAISE EXCEPTION 'The draw has already been made';
    END IF;

    SELECT COUNT(*) INTO v_entries FROM tournament_team WHERE tournament_id = p_tournament_id;
    IF v_entries < 4 OR (v_entries & (v_entries - 1)) <> 0 THEN      -- not a power of two
        RAISE EXCEPTION 'A knockout draw needs 4, 8, 16 ... entries (this one has %); use round robin instead', v_entries;
    END IF;

    SELECT courts INTO v_courts FROM venue WHERE venue_id = p_venue_id;
    IF v_courts IS NULL THEN
        RAISE EXCEPTION 'Venue not found';
    END IF;
    SELECT s.match_duration_minutes INTO v_duration
    FROM tournament t JOIN sport s ON s.sport_id = t.sport_id
    WHERE t.tournament_id = p_tournament_id;

    CALL sp_seed_entries(p_tournament_id);

    FOR i IN 1 .. v_entries / 2 LOOP
        SELECT team_id INTO v_home FROM tournament_team WHERE tournament_id = p_tournament_id AND seed = i;
        SELECT team_id INTO v_away FROM tournament_team WHERE tournament_id = p_tournament_id AND seed = v_entries + 1 - i;
        CALL sp_schedule_match(p_tournament_id, p_venue_id, v_home, v_away,
                               p_start + make_interval(mins => ((i - 1) / v_courts) * v_duration),
                               (i - 1) % v_courts + 1,      -- court
                               1);                          -- round 1
    END LOOP;
END;
$$;
