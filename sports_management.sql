-- =====================================================================
-- CS 341 Database Systems | Fall 2026
-- Multi-Sport Tournament Management System
-- sports_management.sql : the complete database in one script
--
-- Generated from sql/01_schema.sql ... sql/05_sample_data.sql (edit those,
-- not this file). Run it on an EMPTY database, for example:
--   CREATE DATABASE tournament_db;   then connect to it and run this file
--   psql -U postgres -d tournament_db -f sports_management.sql
-- or open it in pgAdmin's Query Tool on tournament_db and execute.
-- The tests are in sql/06_tests.sql (setup.bat / setup.sh runs everything).
-- =====================================================================

SET client_min_messages = warning;


-- #####################################################################
-- 01_schema.sql
-- #####################################################################

-- =====================================================================
-- CS 341 Database Systems | Fall 2026 | Multi-Sport Tournament Management System
-- 01_schema.sql : tables, constraints and indexes            Owner: A
--
-- 8 tables (6 strong entities + 2 associative):
--   sport (discipline), venue, team (entry), player, tournament,
--   tournament_team (registration + standings), match, match_stat
--
-- Changes since Milestone 1 (see docs/MILESTONE1_REVIEW.md):
--   sport           + allows_draw, match_duration_minutes, score_unit     (Q8, Q14, Q15; B5, B6)
--   venue           + courts, surface                                     (Q4, Q13; B5)
--   player          + ranking; jersey_no is now optional                  (Q11; tennis has no shirt numbers)
--   tournament      + format, sponsorship_budget, prize_money             (Q4, Q8-Q10)
--   tournament_team + seed                                                (Q11)
--   match           + court_no, round_no, umpire_name                     (Q4, Q8, Q15)
--   match_stat      stat_type from a fixed list; player_id ON DELETE RESTRICT (B11, B14)
-- =====================================================================

-- Make the script re-runnable on an existing database.
DROP VIEW IF EXISTS v_top_performers, v_upcoming_fixtures, v_points_table CASCADE;
DROP TABLE IF EXISTS match_stat, match, tournament_team, tournament, player, team, venue, sport CASCADE;
DROP FUNCTION IF EXISTS fn_lock_completed_match, fn_validate_match, fn_update_standings,
                        fn_check_roster_limit, fn_validate_match_stat CASCADE;
DROP PROCEDURE IF EXISTS sp_register_team, sp_withdraw_team, sp_seed_entries, sp_make_knockout_draw,
                         sp_schedule_match, sp_record_result, sp_complete_tournament;


-- ---------------------------------------------------------------------
-- sport: one row per discipline. The competition rules are stored as data,
-- so a new discipline (e.g. Tennis Doubles) is a new row, not new code.
-- ---------------------------------------------------------------------
CREATE TABLE sport (
    sport_id               SERIAL PRIMARY KEY,
    name                   VARCHAR(50)  NOT NULL UNIQUE,
    max_roster             INT          NOT NULL CHECK (max_roster > 0),          -- squad size / players per entry
    points_win             INT          NOT NULL DEFAULT 3 CHECK (points_win  >= 0),
    points_draw            INT          NOT NULL DEFAULT 1 CHECK (points_draw >= 0),
    points_loss            INT          NOT NULL DEFAULT 0 CHECK (points_loss >= 0),
    allows_draw            BOOLEAN      NOT NULL DEFAULT TRUE,                    -- Q8: a tennis match always has a winner
    match_duration_minutes INT          NOT NULL DEFAULT 120
                           CHECK (match_duration_minutes BETWEEN 15 AND 600),     -- Q14: 3 or 5 sets
    score_unit             VARCHAR(20)  NOT NULL DEFAULT 'goals'
                           CHECK (score_unit IN ('goals', 'runs', 'points', 'sets', 'rubbers')),  -- Q15
    CONSTRAINT chk_points_order CHECK (points_win >= points_draw AND points_draw >= points_loss)              -- winning is never worth less
);

-- ---------------------------------------------------------------------
-- venue: a ground, arena or tennis centre. A tennis centre runs several
-- courts at the same time, so clashes are checked per court.
-- ---------------------------------------------------------------------
CREATE TABLE venue (
    venue_id    SERIAL PRIMARY KEY,
    name        VARCHAR(100) NOT NULL,
    city        VARCHAR(50)  NOT NULL,
    capacity    INT          NOT NULL CHECK (capacity > 0),
    courts      INT          NOT NULL DEFAULT 1 CHECK (courts > 0),                -- Q4: courts are rented
    surface     VARCHAR(15)  CHECK (surface IN ('synthetic', 'clay', 'grass', 'hard')),  -- Q13 (NULL = not recorded)
    UNIQUE (name, city)
);

-- ---------------------------------------------------------------------
-- team: an ENTRY in one discipline. A football club, a cricket side, a
-- basketball team, a tennis singles player (1 player), a doubles pair the
-- players formed themselves (2, Q12) or a university tennis squad (6).
-- manager_* is the entry's contact person.
-- ---------------------------------------------------------------------
CREATE TABLE team (
    team_id        SERIAL PRIMARY KEY,
    sport_id       INT          NOT NULL REFERENCES sport(sport_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    name           VARCHAR(100) NOT NULL,
    city           VARCHAR(50)  NOT NULL,
    manager_name   VARCHAR(100) NOT NULL,
    manager_email  VARCHAR(120) NOT NULL UNIQUE CHECK (manager_email LIKE '%_@_%._%'),
    UNIQUE (sport_id, name)
);

-- ---------------------------------------------------------------------
-- player: belongs to exactly one entry. The roster limit (sport.max_roster)
-- is enforced by trg_roster_limit (02_triggers_and_draw.sql).
-- ---------------------------------------------------------------------
CREATE TABLE player (
    player_id   SERIAL PRIMARY KEY,
    team_id     INT          NOT NULL REFERENCES team(team_id) ON UPDATE CASCADE ON DELETE CASCADE,
    name        VARCHAR(100) NOT NULL,
    dob         DATE         NOT NULL CHECK (dob < CURRENT_DATE),
    position    VARCHAR(50),
    jersey_no   INT          CHECK (jersey_no BETWEEN 0 AND 99),                  -- NULL for tennis
    ranking     INT          CHECK (ranking > 0),                                 -- Q11: NULL = unranked
    UNIQUE (team_id, jersey_no)                                                   -- NULLs never collide
);

-- ---------------------------------------------------------------------
-- tournament: one competition in one discipline.
-- status: upcoming -> ongoing (first result) -> completed | cancelled
-- ---------------------------------------------------------------------
CREATE TABLE tournament (
    tournament_id       SERIAL PRIMARY KEY,
    sport_id            INT           NOT NULL REFERENCES sport(sport_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    name                VARCHAR(120)  NOT NULL,
    start_date          DATE          NOT NULL,
    end_date            DATE          NOT NULL,
    status              VARCHAR(15)   NOT NULL DEFAULT 'upcoming'
                        CHECK (status IN ('upcoming', 'ongoing', 'completed', 'cancelled')),
    format              VARCHAR(12)   NOT NULL DEFAULT 'round_robin'
                        CHECK (format IN ('round_robin', 'knockout')),            -- Q8-Q10
    sponsorship_budget  NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (sponsorship_budget >= 0),  -- Q4
    prize_money         NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (prize_money >= 0),         -- Q4
    CONSTRAINT chk_tournament_dates CHECK (end_date >= start_date),
    CONSTRAINT chk_prize_within_budget CHECK (prize_money <= sponsorship_budget),                                    -- Q4: prizes come out of the budget
    UNIQUE (sport_id, name)
);

-- ---------------------------------------------------------------------
-- tournament_team: registration of an entry in a tournament, plus its
-- standings. played/won/drawn/lost/points are derived values kept up to
-- date by trg_update_standings (documented, intentional redundancy).
-- ---------------------------------------------------------------------
CREATE TABLE tournament_team (
    tournament_id  INT NOT NULL REFERENCES tournament(tournament_id) ON UPDATE CASCADE ON DELETE CASCADE,
    team_id        INT NOT NULL REFERENCES team(team_id)             ON UPDATE CASCADE ON DELETE CASCADE,
    played         INT NOT NULL DEFAULT 0 CHECK (played >= 0),
    won            INT NOT NULL DEFAULT 0 CHECK (won    >= 0),
    drawn          INT NOT NULL DEFAULT 0 CHECK (drawn  >= 0),
    lost           INT NOT NULL DEFAULT 0 CHECK (lost   >= 0),
    points         INT NOT NULL DEFAULT 0 CHECK (points >= 0),
    seed           INT CHECK (seed > 0),                                          -- Q11: set by sp_seed_entries
    PRIMARY KEY (tournament_id, team_id),
    UNIQUE (tournament_id, seed),
    CONSTRAINT chk_played_total CHECK (played = won + drawn + lost)
);

-- ---------------------------------------------------------------------
-- match: one fixture between two registered entries, on one court.
-- Scheduling rules (court clash, one match a day, rest period, knockout and
-- round-robin rules) live in trg_validate_match.
-- ---------------------------------------------------------------------
CREATE TABLE match (
    match_id        SERIAL PRIMARY KEY,
    tournament_id   INT          NOT NULL REFERENCES tournament(tournament_id) ON UPDATE CASCADE ON DELETE CASCADE,
    venue_id        INT          NOT NULL REFERENCES venue(venue_id)           ON UPDATE CASCADE ON DELETE RESTRICT,
    court_no        INT          NOT NULL DEFAULT 1 CHECK (court_no > 0),
    round_no        INT          NOT NULL DEFAULT 1 CHECK (round_no > 0),         -- knockout round (1 = first)
    home_team_id    INT          NOT NULL REFERENCES team(team_id)             ON UPDATE CASCADE ON DELETE RESTRICT,
    away_team_id    INT          NOT NULL REFERENCES team(team_id)             ON UPDATE CASCADE ON DELETE RESTRICT,
    match_datetime  TIMESTAMP    NOT NULL,
    home_score      INT          CHECK (home_score >= 0),                         -- in sport.score_unit
    away_score      INT          CHECK (away_score >= 0),
    umpire_name     VARCHAR(100),                                                 -- Q15
    status          VARCHAR(15)  NOT NULL DEFAULT 'scheduled'
                    CHECK (status IN ('scheduled', 'completed', 'cancelled')),
    CONSTRAINT chk_two_different_entries CHECK (home_team_id <> away_team_id),
    -- a result is complete only with both scores and the umpire who recorded it (Q15)
    CONSTRAINT chk_completed_has_result CHECK (status <> 'completed'
           OR (home_score IS NOT NULL AND away_score IS NOT NULL AND umpire_name IS NOT NULL)),
    -- a match that has not been completed has no score
    CONSTRAINT chk_unplayed_has_no_score CHECK (status = 'completed' OR (home_score IS NULL AND away_score IS NULL))
);

-- ---------------------------------------------------------------------
-- match_stat: one figure for one player in one completed match.
-- Each stat is a row, not a column (1NF).
-- ---------------------------------------------------------------------
CREATE TABLE match_stat (
    match_id    INT         NOT NULL REFERENCES match(match_id)   ON UPDATE CASCADE ON DELETE CASCADE,
    player_id   INT         NOT NULL REFERENCES player(player_id) ON UPDATE CASCADE ON DELETE RESTRICT,  -- B14
    stat_type   VARCHAR(30) NOT NULL
                CHECK (stat_type IN ('goals', 'assists', 'runs', 'wickets', 'catches', 'points', 'rebounds',
                                     'aces', 'double_faults', 'sets_won', 'rubbers_won')),               -- B11
    stat_value  INT         NOT NULL CHECK (stat_value >= 0),
    PRIMARY KEY (match_id, player_id, stat_type)
);


-- ---------------------------------------------------------------------
-- Indexes. PostgreSQL indexes primary keys and UNIQUE columns itself, but
-- not foreign keys, so the FKs used by joins and trigger checks get one.
-- ---------------------------------------------------------------------
CREATE INDEX idx_match_tournament       ON match(tournament_id);
CREATE INDEX idx_match_venue_court_time ON match(venue_id, court_no, match_datetime);  -- court-clash check
CREATE INDEX idx_match_home_team        ON match(home_team_id);                        -- rest-period check
CREATE INDEX idx_match_away_team        ON match(away_team_id);
CREATE INDEX idx_player_team            ON player(team_id);                            -- roster count

-- #####################################################################
-- 02_triggers_and_draw.sql
-- #####################################################################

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

-- #####################################################################
-- 03_procedures.sql
-- #####################################################################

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

-- #####################################################################
-- 04_views.sql
-- #####################################################################

-- =====================================================================
-- CS 341 | Multi-Sport Tournament Management System
-- 04_views.sql : read-only views for the screens               Owner: C
--
--   v_points_table       ranked standings per tournament          (S6)
--   v_upcoming_fixtures  future scheduled matches, with court info (S2, S7)
--   v_top_performers     stat totals per player per tournament     (S9)
--
-- Views carry no ORDER BY; each screen orders its own query (B12).
-- =====================================================================


-- Standings. Ties on points are broken by wins; entries still level share a position.
CREATE VIEW v_points_table AS
SELECT tt.tournament_id, t.name AS tournament, t.format, tm.team_id, tm.name AS team, tt.seed,
       tt.played, tt.won, tt.drawn, tt.lost, tt.points,
       RANK() OVER (PARTITION BY tt.tournament_id ORDER BY tt.points DESC, tt.won DESC) AS position
FROM tournament_team tt
JOIN tournament t ON t.tournament_id = tt.tournament_id
JOIN team tm      ON tm.team_id = tt.team_id;
-- e.g. SELECT * FROM v_points_table WHERE tournament_id = 1 ORDER BY position, team;


-- "Upcoming" means scheduled AND in the future (B12).
CREATE VIEW v_upcoming_fixtures AS
SELECT m.match_id, m.tournament_id, t.name AS tournament, s.name AS sport, m.round_no,
       m.match_datetime, h.name AS home_entry, a.name AS away_entry,
       v.name AS venue, m.court_no, v.surface, v.city
FROM match m
JOIN tournament t ON t.tournament_id = m.tournament_id
JOIN sport s      ON s.sport_id = t.sport_id
JOIN team h       ON h.team_id = m.home_team_id
JOIN team a       ON a.team_id = m.away_team_id
JOIN venue v      ON v.venue_id = m.venue_id
WHERE m.status = 'scheduled'
  AND m.match_datetime >= LOCALTIMESTAMP;
-- e.g. SELECT * FROM v_upcoming_fixtures ORDER BY match_datetime;


-- Leaderboards: one row per player, tournament and stat type.
CREATE VIEW v_top_performers AS
SELECT t.tournament_id, t.name AS tournament, ms.stat_type, p.player_id, p.name AS player,
       tm.name AS team, SUM(ms.stat_value) AS total
FROM match_stat ms
JOIN match m      ON m.match_id = ms.match_id
JOIN tournament t ON t.tournament_id = m.tournament_id
JOIN player p     ON p.player_id = ms.player_id
JOIN team tm      ON tm.team_id = p.team_id
GROUP BY t.tournament_id, t.name, ms.stat_type, p.player_id, p.name, tm.name;
-- e.g. SELECT * FROM v_top_performers WHERE tournament_id = 2 AND stat_type = 'runs' ORDER BY total DESC LIMIT 10;

-- #####################################################################
-- 05_sample_data.sql
-- #####################################################################

-- =====================================================================
-- CS 341 | Multi-Sport Tournament Management System
-- 05_sample_data.sql : simulated sample data                 Owner: A
--
-- Rules this file follows (PROJECT_GUIDE.md section 3, Step 4):
--  * All data is invented.
--  * Dates are relative to CURRENT_DATE, so there are always past results
--    and future fixtures, whatever day the demo happens.
--  * Scores match sport.score_unit, and a side's player stats never add up
--    to more than its score.
--  * Registrations, fixtures and results go through the procedures, never
--    raw INSERTs, so loading this file already exercises every trigger.
--  * The database is rebuilt from scratch each time, so IDs are fixed.
--    They are written in the comments; CALL arguments must be literals.
--
-- What it contains
--   Tournament                                   Discipline      Format       State
--   1 Karachi Premier Football League 2026      Football        round robin  ongoing   (4 of 6 played)
--   2 Sindh T20 Cup 2026                         Cricket         round robin  completed
--   3 IBA Inter-Club Basketball Cup              Basketball      round robin  ongoing   (1 of 3 played)
--   4 IBA Open 2026 - Men's Singles              Tennis Singles  knockout     ongoing   (QF + SF played, final to come)
--   5 IBA Doubles Round Robin 2026               Tennis Doubles  round robin  ongoing   (3 pairs: too few for a knockout, Q9)
--   6 Inter-University Tennis Team Championship  Tennis Team     round robin  ongoing   (4 of 6 ties played)
--   7 IBA Open 2026 - Women's Singles            Tennis Singles  knockout     upcoming  (4 entries, draw not made yet)
-- =====================================================================


-- ---------------------------------------------------------------------
-- Disciplines (sport_id 1-6)
-- ---------------------------------------------------------------------
INSERT INTO sport (name, max_roster, points_win, points_draw, points_loss,
                   allows_draw, match_duration_minutes, score_unit) VALUES
('Football',       20, 3, 1, 0, TRUE,  120, 'goals'),     -- 1
('Cricket',        15, 2, 1, 0, TRUE,  210, 'runs'),      -- 2  T20: about 3.5 h
('Basketball',     12, 2, 0, 0, FALSE, 120, 'points'),    -- 3
('Tennis Singles',  1, 2, 0, 0, FALSE,  90, 'sets'),      -- 4  Q8: entry = one player
('Tennis Doubles',  2, 2, 0, 0, FALSE,  90, 'sets'),      -- 5  Q8, Q12: entry = the pair
('Tennis Team',     6, 2, 0, 0, FALSE, 180, 'rubbers');   -- 6  Q8, Q2: entry = university squad


-- ---------------------------------------------------------------------
-- Venues (venue_id 1-6)
-- ---------------------------------------------------------------------
INSERT INTO venue (name, city, capacity, courts, surface) VALUES
('National Stadium',     'Karachi', 34000, 1, 'grass'),       -- 1
('KMC Football Stadium', 'Karachi', 10000, 1, 'grass'),       -- 2
('IBA Sports Complex',   'Karachi',  2500, 2, 'hard'),        -- 3
('Karsaz Indoor Arena',  'Karachi',  1500, 2, 'hard'),        -- 4
('IBA Tennis Courts',    'Karachi',   300, 4, 'synthetic'),   -- 5  Q13
('City Clay Courts',     'Karachi',   200, 3, 'clay');        -- 6  Q13


-- ---------------------------------------------------------------------
-- Entries (team_id 1-29)
-- ---------------------------------------------------------------------
INSERT INTO team (sport_id, name, city, manager_name, manager_email) VALUES
-- Football 1-4
(1, 'Karachi Strikers', 'Karachi', 'Ahsan Raza',     'ahsan@strikers.pk'),          -- 1
(1, 'Lyari Lions',      'Karachi', 'Bilal Shah',     'bilal@lyarilions.pk'),        -- 2
(1, 'Clifton United',   'Karachi', 'Sara Malik',     'sara@cliftonunited.pk'),      -- 3
(1, 'Defence FC',       'Karachi', 'Omar Farooq',    'omar@defencefc.pk'),          -- 4
-- Cricket 5-7
(2, 'Sindh Warriors',   'Karachi', 'Hamza Ali',      'hamza@sindhwarriors.pk'),     -- 5
(2, 'Port City Kings',  'Karachi', 'Imran Qureshi',  'imran@portcitykings.pk'),     -- 6
(2, 'Seaview Riders',   'Karachi', 'Zainab Khan',    'zainab@seaviewriders.pk'),    -- 7
-- Basketball 8-10
(3, 'IBA Hoopers',      'Karachi', 'Daniyal Sheikh', 'daniyal@ibahoopers.pk'),      -- 8
(3, 'Gulshan Giants',   'Karachi', 'Faizan Ahmed',   'faizan@gulshangiants.pk'),    -- 9
(3, 'Saddar Slammers',  'Karachi', 'Hira Noor',      'hira@saddarslammers.pk'),     -- 10
-- Tennis singles, men 11-18: the entry is the player, who is also the contact
(4, 'Hamza Rauf',       'Karachi', 'Hamza Rauf',     'hamza.rauf@mail.pk'),         -- 11
(4, 'Ali Haider',       'Karachi', 'Ali Haider',     'ali.haider@mail.pk'),         -- 12
(4, 'Saad Mirza',       'Karachi', 'Saad Mirza',     'saad.mirza@mail.pk'),         -- 13
(4, 'Usman Khalid',     'Karachi', 'Usman Khalid',   'usman.khalid@mail.pk'),       -- 14
(4, 'Bilal Ahmed',      'Karachi', 'Bilal Ahmed',    'bilal.ahmed@mail.pk'),        -- 15
(4, 'Zain Siddiqui',    'Karachi', 'Zain Siddiqui',  'zain.siddiqui@mail.pk'),      -- 16
(4, 'Faraz Hussain',    'Karachi', 'Faraz Hussain',  'faraz.hussain@mail.pk'),      -- 17
(4, 'Omer Javed',       'Karachi', 'Omer Javed',     'omer.javed@mail.pk'),         -- 18
-- Tennis doubles 19-21: pairs the players formed themselves (Q12)
(5, 'Ahmed / Bukhari',  'Karachi', 'Talal Ahmed',    'talal.ahmed@mail.pk'),        -- 19
(5, 'Lodhi / Qureshi',  'Karachi', 'Musa Lodhi',     'musa.lodhi@mail.pk'),         -- 20
(5, 'Rana / Siddiq',    'Lahore',  'Fahim Rana',     'fahim.rana@mail.pk'),         -- 21
-- Tennis team 22-25: university squads (Q2)
(6, 'IBA Karachi',      'Karachi', 'Kamran Saleem',  'tennis@iba-sports.pk'),       -- 22
(6, 'NED University',   'Karachi', 'Asad Mehmood',   'tennis@ned-sports.pk'),       -- 23
(6, 'Habib University', 'Karachi', 'Nida Farhan',    'tennis@habib-sports.pk'),     -- 24
(6, 'FAST Karachi',     'Karachi', 'Rashid Latif',   'tennis@fast-sports.pk'),      -- 25
-- Tennis singles, women 26-29
(4, 'Ayesha Kamran',    'Karachi', 'Ayesha Kamran',  'ayesha.kamran@mail.pk'),      -- 26
(4, 'Mahnoor Tariq',    'Karachi', 'Mahnoor Tariq',  'mahnoor.tariq@mail.pk'),      -- 27
(4, 'Sana Iqbal',       'Lahore',  'Sana Iqbal',     'sana.iqbal@mail.pk'),         -- 28
(4, 'Zoya Hassan',      'Karachi', 'Zoya Hassan',    'zoya.hassan@mail.pk');        -- 29


-- ---------------------------------------------------------------------
-- Players. Every player name is unique, so stats below can look players up
-- by name. Squads are below max_roster, except the tennis entries, which
-- are exactly full (1 or 2), and FAST Karachi, which has 5 of 6 so the demo
-- can add a 6th and then see a 7th rejected.
-- ---------------------------------------------------------------------
INSERT INTO player (team_id, name, dob, position, jersey_no) VALUES
-- 1 Karachi Strikers
(1, 'Usman Tariq',    '2000-03-14', 'Forward',    9),
(1, 'Kamran Baig',    '1998-07-21', 'Midfielder', 8),
(1, 'Adeel Hussain',  '1999-11-02', 'Goalkeeper', 1),
(1, 'Faisal Karim',   '2001-05-19', 'Defender',   5),
(1, 'Nadeem Abbas',   '1997-08-30', 'Defender',   4),
(1, 'Waleed Anjum',   '2002-01-07', 'Midfielder', 10),
(1, 'Hasnain Raza',   '2000-12-12', 'Forward',    11),
-- 2 Lyari Lions
(2, 'Rizwan Lashari', '2001-01-30', 'Forward',    10),
(2, 'Saad Baloch',    '1997-05-18', 'Defender',   4),
(2, 'Tahir Jamil',    '2000-09-09', 'Goalkeeper', 1),
(2, 'Jawad Brohi',    '1999-04-04', 'Midfielder', 8),
(2, 'Arsalan Khoso',  '2002-10-21', 'Defender',   5),
(2, 'Nabeel Jatoi',   '2001-06-15', 'Forward',    9),
(2, 'Sohail Magsi',   '1998-02-27', 'Midfielder', 6),
-- 3 Clifton United
(3, 'Noman Siddiqui', '1999-02-25', 'Forward',    11),
(3, 'Waqar Iqbal',    '2002-06-12', 'Midfielder', 6),
(3, 'Raheel Ansari',  '1998-09-03', 'Goalkeeper', 1),
(3, 'Danish Kazmi',   '2000-07-17', 'Defender',   2),
(3, 'Ammar Rizvi',    '2001-03-22', 'Defender',   5),
(3, 'Sameer Naqvi',   '1999-12-01', 'Midfielder', 8),
(3, 'Haris Zaidi',    '2003-05-09', 'Forward',    9),
-- 4 Defence FC
(4, 'Fahad Mirza',    '1998-12-05', 'Forward',    7),
(4, 'Yasir Qazi',     '2001-08-27', 'Defender',   3),
(4, 'Mohsin Abbasi',  '1997-11-14', 'Goalkeeper', 1),
(4, 'Taimoor Shah',   '2000-04-28', 'Defender',   4),
(4, 'Uzair Malik',    '2002-09-19', 'Midfielder', 8),
(4, 'Zeeshan Haq',    '1999-01-11', 'Midfielder', 10),
(4, 'Rafay Butt',     '2001-10-02', 'Forward',    9),
-- 5 Sindh Warriors
(5, 'Babar Hashmi',   '1996-10-10', 'Batsman',      56),
(5, 'Shahid Memon',   '1995-04-03', 'Bowler',       12),
(5, 'Arif Soomro',    '1998-06-24', 'Batsman',      7),
(5, 'Imtiaz Channa',  '1997-02-13', 'All-rounder',  22),
(5, 'Majid Pirzada',  '1999-08-08', 'Wicketkeeper', 33),
(5, 'Naveed Shaikh',  '2000-11-29', 'Bowler',       44),
(5, 'Qasim Larik',    '2001-03-16', 'Bowler',       91),
-- 6 Port City Kings
(6, 'Junaid Rao',     '1997-07-07', 'All-rounder',  23),
(6, 'Asif Dar',       '1999-01-19', 'Bowler',       45),
(6, 'Kashan Mirza',   '1998-05-05', 'Batsman',      14),
(6, 'Owais Ghani',    '2000-02-20', 'Batsman',      17),
(6, 'Saqib Lodhi',    '1996-12-30', 'Wicketkeeper', 27),
(6, 'Wasif Naqvi',    '2001-07-23', 'Bowler',       61),
(6, 'Ehtisham Khan',  '1999-09-12', 'Bowler',       88),
-- 7 Seaview Riders
(7, 'Kashif Anwar',   '2000-05-22', 'Batsman',      18),
(7, 'Rehan Gul',      '1998-03-30', 'Wicketkeeper', 77),
(7, 'Zubair Hingoro', '1997-10-06', 'Batsman',      3),
(7, 'Adnan Shar',     '1999-06-18', 'All-rounder',  21),
(7, 'Moiz Kalhoro',   '2001-01-25', 'Bowler',       31),
(7, 'Salman Tunio',   '2000-08-14', 'Bowler',       66),
(7, 'Fawad Jamali',   '1998-11-03', 'Batsman',      9),
-- 8 IBA Hoopers
(8, 'Ali Zafar',      '2002-02-14', 'Guard',   3),
(8, 'Hassan Javed',   '2001-09-23', 'Center',  15),
(8, 'Mustafa Ilyas',  '2003-04-01', 'Forward', 7),
(8, 'Daud Hamid',     '2002-12-19', 'Guard',   11),
(8, 'Ahad Nisar',     '2001-06-06', 'Forward', 23),
(8, 'Bilawal Saeed',  '2000-10-10', 'Center',  32),
-- 9 Gulshan Giants
(9, 'Murtaza Khan',   '2000-11-11', 'Forward', 8),
(9, 'Shayan Butt',    '2003-04-16', 'Guard',   5),
(9, 'Rohail Asghar',  '2001-02-02', 'Center',  12),
(9, 'Umer Farid',     '2002-07-27', 'Guard',   4),
(9, 'Saim Latif',     '1999-05-31', 'Forward', 20),
(9, 'Hammad Tahir',   '2000-09-15', 'Forward', 33),
-- 10 Saddar Slammers
(10, 'Talha Mansoor', '1999-06-06', 'Center',  21),
(10, 'Owais Rehman',  '2001-12-01', 'Forward', 14),
(10, 'Ibrahim Junejo','2002-03-03', 'Guard',   2),
(10, 'Kaleem Akbar',  '2000-01-20', 'Guard',   6),
(10, 'Sufyan Rauf',   '2001-08-08', 'Forward', 10),
(10, 'Areeb Kamal',   '2003-10-30', 'Center',  34);

-- Tennis players: no jersey numbers; ranking drives seeding (Q11)
INSERT INTO player (team_id, name, dob, position, ranking) VALUES
-- Men's singles 11-18
(11, 'Hamza Rauf',       '2001-04-12', 'Singles', 5),
(12, 'Ali Haider',       '2000-09-30', 'Singles', 2),
(13, 'Saad Mirza',       '2002-01-18', 'Singles', 11),
(14, 'Usman Khalid',     '1999-06-05', 'Singles', 1),
(15, 'Bilal Ahmed',      '2003-02-22', 'Singles', 8),
(16, 'Zain Siddiqui',    '2001-11-09', 'Singles', 3),
(17, 'Faraz Hussain',    '2002-07-14', 'Singles', NULL),   -- unranked, so seeded last
(18, 'Omer Javed',       '2000-03-27', 'Singles', 14),
-- Doubles pairs 19-21 (exactly 2 each)
(19, 'Talal Ahmed',      '2000-08-21', 'Doubles', 6),
(19, 'Shehryar Bukhari', '2001-01-09', 'Doubles', 9),
(20, 'Musa Lodhi',       '1999-03-17', 'Doubles', 4),
(20, 'Hamid Qureshi',    '2002-05-28', 'Doubles', 12),
(21, 'Fahim Rana',       '2000-12-24', 'Doubles', NULL),
(21, 'Junaid Siddiq',    '2001-10-13', 'Doubles', 15),
-- 22 IBA Karachi (6)
(22, 'Hasan Abidi',      '2003-01-15', 'Singles', 20),
(22, 'Mikail Saeed',     '2004-04-02', 'Singles', 25),
(22, 'Yahya Baig',       '2003-09-09', 'Singles', 31),
(22, 'Rayyan Sheikh',    '2004-06-20', 'Doubles', NULL),
(22, 'Abdullah Noor',    '2002-11-11', 'Doubles', NULL),
(22, 'Shahzaib Ali',     '2003-07-07', 'Doubles', NULL),
-- 23 NED University (6)
(23, 'Areeb Hashmi',     '2002-02-18', 'Singles', 18),
(23, 'Taha Rizwan',      '2003-05-05', 'Singles', 27),
(23, 'Daniyal Akram',    '2004-01-30', 'Singles', NULL),
(23, 'Sarim Javed',      '2003-08-16', 'Doubles', NULL),
(23, 'Moeed Anwar',      '2002-12-03', 'Doubles', NULL),
(23, 'Huzaifa Khan',     '2004-03-25', 'Doubles', NULL),
-- 24 Habib University (6)
(24, 'Saif Ullah',       '2003-10-10', 'Singles', 22),
(24, 'Ahsan Zubair',     '2002-06-06', 'Singles', 35),
(24, 'Ali Raza Kazmi',   '2004-02-14', 'Singles', NULL),
(24, 'Hamza Irfan',      '2003-04-19', 'Doubles', NULL),
(24, 'Fahad Waqas',      '2002-09-27', 'Doubles', NULL),
(24, 'Mehdi Abbas',      '2004-07-01', 'Doubles', NULL),
-- 25 FAST Karachi (5 of 6: room for one more)
(25, 'Usama Tariq',      '2003-03-03', 'Singles', 30),
(25, 'Bilal Shakeel',    '2002-08-08', 'Singles', NULL),
(25, 'Zohaib Hassan',    '2004-05-12', 'Singles', NULL),
(25, 'Waleed Arif',      '2003-12-21', 'Doubles', NULL),
(25, 'Danish Ali',       '2002-10-05', 'Doubles', NULL),
-- Women's singles 26-29
(26, 'Ayesha Kamran',    '2002-05-14', 'Singles', 3),
(27, 'Mahnoor Tariq',    '2001-09-01', 'Singles', 1),
(28, 'Sana Iqbal',       '2003-02-11', 'Singles', 7),
(29, 'Zoya Hassan',      '2004-06-23', 'Singles', NULL);


-- ---------------------------------------------------------------------
-- Tournaments (tournament_id 1-7). All start as 'upcoming' (the default);
-- the procedures move them on.
-- ---------------------------------------------------------------------
INSERT INTO tournament (sport_id, name, start_date, end_date, format, sponsorship_budget, prize_money) VALUES
(1, 'Karachi Premier Football League 2026',      CURRENT_DATE - 15, CURRENT_DATE + 15, 'round_robin', 2000000, 500000),  -- 1
(2, 'Sindh T20 Cup 2026',                        CURRENT_DATE - 30, CURRENT_DATE - 10, 'round_robin', 3000000, 1000000), -- 2
(3, 'IBA Inter-Club Basketball Cup',             CURRENT_DATE - 5,  CURRENT_DATE + 10, 'round_robin',  800000, 200000),  -- 3
(4, 'IBA Open 2026 - Men''s Singles',            CURRENT_DATE - 5,  CURRENT_DATE + 5,  'knockout',     500000, 150000),  -- 4
(5, 'IBA Doubles Round Robin 2026',              CURRENT_DATE - 4,  CURRENT_DATE + 3,  'round_robin',  300000,  80000),  -- 5
(6, 'Inter-University Tennis Team Championship', CURRENT_DATE - 6,  CURRENT_DATE + 6,  'round_robin', 1200000, 300000),  -- 6
(4, 'IBA Open 2026 - Women''s Singles',          CURRENT_DATE + 3,  CURRENT_DATE + 8,  'knockout',     400000, 120000);  -- 7


-- ---------------------------------------------------------------------
-- Registrations (sp_register_team checks the discipline matches and the
-- tournament is still upcoming)
-- ---------------------------------------------------------------------
CALL sp_register_team(1, 1);  CALL sp_register_team(1, 2);  CALL sp_register_team(1, 3);  CALL sp_register_team(1, 4);
CALL sp_register_team(2, 5);  CALL sp_register_team(2, 6);  CALL sp_register_team(2, 7);
CALL sp_register_team(3, 8);  CALL sp_register_team(3, 9);  CALL sp_register_team(3, 10);
CALL sp_register_team(4, 11); CALL sp_register_team(4, 12); CALL sp_register_team(4, 13); CALL sp_register_team(4, 14);
CALL sp_register_team(4, 15); CALL sp_register_team(4, 16); CALL sp_register_team(4, 17); CALL sp_register_team(4, 18);
CALL sp_register_team(5, 19); CALL sp_register_team(5, 20); CALL sp_register_team(5, 21);
CALL sp_register_team(6, 22); CALL sp_register_team(6, 23); CALL sp_register_team(6, 24); CALL sp_register_team(6, 25);
CALL sp_register_team(7, 26); CALL sp_register_team(7, 27); CALL sp_register_team(7, 28); CALL sp_register_team(7, 29);


-- ---------------------------------------------------------------------
-- 1. Football league (round robin, KMC Football Stadium, 1 pitch)
--    6 fixtures = every pair once; 4 played, 2 to come
-- sp_schedule_match(tournament, venue, home, away, datetime, court, round)
-- ---------------------------------------------------------------------
CALL sp_schedule_match(1, 2, 1, 2, (CURRENT_DATE - 14) + TIME '18:00');   -- match 1
CALL sp_schedule_match(1, 2, 3, 4, (CURRENT_DATE - 13) + TIME '18:00');   -- match 2
CALL sp_schedule_match(1, 2, 1, 3, (CURRENT_DATE - 7)  + TIME '18:00');   -- match 3
CALL sp_schedule_match(1, 2, 2, 4, (CURRENT_DATE - 6)  + TIME '18:00');   -- match 4
CALL sp_schedule_match(1, 2, 1, 4, (CURRENT_DATE + 3)  + TIME '18:00');   -- match 5 (upcoming)
CALL sp_schedule_match(1, 2, 2, 3, (CURRENT_DATE + 4)  + TIME '18:00');   -- match 6 (upcoming)

CALL sp_record_result(1, 2, 1, 'Khalid Mehmood');   -- Strikers 2-1 Lions; tournament becomes ongoing
CALL sp_record_result(2, 1, 1, 'Asif Iqbal');       -- Clifton 1-1 Defence (football allows draws)
CALL sp_record_result(3, 0, 2, 'Khalid Mehmood');   -- Strikers 0-2 Clifton
CALL sp_record_result(4, 2, 0, 'Tariq Jameel');     -- Lions 2-0 Defence


-- ---------------------------------------------------------------------
-- 2. Cricket T20 cup (round robin, National Stadium) - finished
-- ---------------------------------------------------------------------
CALL sp_schedule_match(2, 1, 5, 6, (CURRENT_DATE - 25) + TIME '14:00');   -- match 7
CALL sp_schedule_match(2, 1, 6, 7, (CURRENT_DATE - 22) + TIME '14:00');   -- match 8
CALL sp_schedule_match(2, 1, 5, 7, (CURRENT_DATE - 18) + TIME '14:00');   -- match 9

CALL sp_record_result(7, 165, 142, 'Aleem Dar');      -- Warriors won by 23 runs
CALL sp_record_result(8, 160, 178, 'Ahsan Raza');     -- Riders won by 18 runs
CALL sp_record_result(9, 130, 134, 'Aleem Dar');      -- Riders won by 4 runs
CALL sp_complete_tournament(2);                       -- nothing left to play


-- ---------------------------------------------------------------------
-- 3. Basketball cup (round robin, indoor arenas)
-- ---------------------------------------------------------------------
CALL sp_schedule_match(3, 4, 8, 9,  (CURRENT_DATE - 2) + TIME '19:00');          -- match 10
CALL sp_schedule_match(3, 4, 9, 10, (CURRENT_DATE + 2) + TIME '19:00', 2);       -- match 11 (upcoming, court 2)
CALL sp_schedule_match(3, 3, 8, 10, (CURRENT_DATE + 5) + TIME '19:00');          -- match 12 (upcoming)

CALL sp_record_result(10, 78, 71, 'Nasir Hussain');


-- ---------------------------------------------------------------------
-- 4. Men's singles knockout (IBA Tennis Courts, 4 courts)
-- Q11: seeds follow the rankings:
--   seed 1 Usman Khalid (14), 2 Ali Haider (12), 3 Zain Siddiqui (16),
--   4 Hamza Rauf (11), 5 Bilal Ahmed (15), 6 Saad Mirza (13),
--   7 Omer Javed (18), 8 Faraz Hussain (17, unranked)
-- The draw makes the quarter-finals 1v8, 2v7, 3v6, 4v5 on courts 1-4.
-- ---------------------------------------------------------------------
CALL sp_make_knockout_draw(4, 5, (CURRENT_DATE - 3) + TIME '10:00');   -- matches 13-16

CALL sp_record_result(13, 2, 0, 'Saima Akhtar');   -- QF1 Usman Khalid (1) d. Faraz Hussain (8)
CALL sp_record_result(14, 2, 1, 'Rehan Siddiqui'); -- QF2 Ali Haider (2) d. Omer Javed (7)
CALL sp_record_result(15, 1, 2, 'Saima Akhtar');   -- QF3 Saad Mirza (6) upsets Zain Siddiqui (3)
CALL sp_record_result(16, 2, 1, 'Rehan Siddiqui'); -- QF4 Hamza Rauf (4) d. Bilal Ahmed (5)

-- Semi-finals (round 2): winner QF1 v winner QF4, winner QF2 v winner QF3
CALL sp_schedule_match(4, 5, 14, 11, (CURRENT_DATE - 1) + TIME '10:00', 1, 2);   -- match 17
CALL sp_schedule_match(4, 5, 12, 13, (CURRENT_DATE - 1) + TIME '10:00', 2, 2);   -- match 18
CALL sp_record_result(17, 2, 1, 'Saima Akhtar');   -- Usman Khalid d. Hamza Rauf
CALL sp_record_result(18, 2, 0, 'Rehan Siddiqui'); -- Ali Haider d. Saad Mirza

-- Final (round 3): seed 1 v seed 2, still to be played
CALL sp_schedule_match(4, 5, 14, 12, (CURRENT_DATE + 2) + TIME '16:00', 1, 3);   -- match 19 (upcoming)


-- ---------------------------------------------------------------------
-- 5. Doubles round robin (City Clay Courts). Q9: 3 pairs are too few for
--    a knockout draw, so every pair plays every other pair once.
--    Q14: one match per day per entry, so the three ties are on 3 days.
-- ---------------------------------------------------------------------
CALL sp_schedule_match(5, 6, 19, 20, (CURRENT_DATE - 2) + TIME '11:00');   -- match 20
CALL sp_schedule_match(5, 6, 20, 21, (CURRENT_DATE - 1) + TIME '11:00');   -- match 21
CALL sp_schedule_match(5, 6, 19, 21, (CURRENT_DATE + 1) + TIME '11:00');   -- match 22 (upcoming)

CALL sp_record_result(20, 2, 1, 'Farah Naz');
CALL sp_record_result(21, 0, 2, 'Farah Naz');


-- ---------------------------------------------------------------------
-- 6. Inter-university team championship (IBA Tennis Courts).
--    A tie is 3 rubbers (2 singles + 1 doubles), so scores are 2-1 or 3-0.
--    Ties run 14:00-17:00, after the singles draw has finished on court.
-- ---------------------------------------------------------------------
CALL sp_schedule_match(6, 5, 22, 23, (CURRENT_DATE - 4) + TIME '14:00', 1);   -- match 23
CALL sp_schedule_match(6, 5, 24, 25, (CURRENT_DATE - 4) + TIME '14:00', 2);   -- match 24
CALL sp_schedule_match(6, 5, 22, 24, (CURRENT_DATE - 2) + TIME '14:00', 1);   -- match 25
CALL sp_schedule_match(6, 5, 23, 25, (CURRENT_DATE - 2) + TIME '14:00', 2);   -- match 26
CALL sp_schedule_match(6, 5, 22, 25, (CURRENT_DATE + 1) + TIME '14:00', 1);   -- match 27 (upcoming)
CALL sp_schedule_match(6, 5, 23, 24, (CURRENT_DATE + 1) + TIME '14:00', 2);   -- match 28 (upcoming)

CALL sp_record_result(23, 2, 1, 'Imran Shah');   -- IBA 2-1 NED
CALL sp_record_result(24, 3, 0, 'Sadia Raza');   -- Habib 3-0 FAST
CALL sp_record_result(25, 1, 2, 'Imran Shah');   -- IBA 1-2 Habib
CALL sp_record_result(26, 2, 1, 'Sadia Raza');   -- NED 2-1 FAST


-- 7. Women's singles: 4 entries registered, no draw yet. In the demo, run
--    CALL sp_make_knockout_draw(7, 6, (CURRENT_DATE + 4) + TIME '10:00');


-- ---------------------------------------------------------------------
-- Player statistics, for completed matches only (trg_validate_match_stat).
-- Looked up by player name; the final check below fails loudly on a typo.
-- ---------------------------------------------------------------------
CREATE TEMP TABLE stat_load (match_id INT, player VARCHAR(100), stat_type VARCHAR(30), stat_value INT);
INSERT INTO stat_load VALUES
-- football (goals per side never exceed the score)
(1, 'Usman Tariq', 'goals', 2),  (1, 'Kamran Baig', 'assists', 1),  (1, 'Rizwan Lashari', 'goals', 1),
(2, 'Noman Siddiqui', 'goals', 1), (2, 'Fahad Mirza', 'goals', 1),
(3, 'Haris Zaidi', 'goals', 1),  (3, 'Noman Siddiqui', 'goals', 1), (3, 'Sameer Naqvi', 'assists', 2),
(4, 'Rizwan Lashari', 'goals', 1), (4, 'Nabeel Jatoi', 'goals', 1), (4, 'Jawad Brohi', 'assists', 1),
-- cricket (runs per side never exceed the total)
(7, 'Babar Hashmi', 'runs', 78), (7, 'Arif Soomro', 'runs', 45), (7, 'Shahid Memon', 'wickets', 3),
(7, 'Junaid Rao', 'runs', 61),   (7, 'Kashan Mirza', 'runs', 38), (7, 'Asif Dar', 'wickets', 2),
(8, 'Owais Ghani', 'runs', 72),  (8, 'Junaid Rao', 'runs', 40),   (8, 'Wasif Naqvi', 'wickets', 2),
(8, 'Kashif Anwar', 'runs', 66), (8, 'Fawad Jamali', 'runs', 51), (8, 'Moiz Kalhoro', 'wickets', 3),
(9, 'Babar Hashmi', 'runs', 52), (9, 'Imtiaz Channa', 'wickets', 2), (9, 'Majid Pirzada', 'catches', 2),
(9, 'Zubair Hingoro', 'runs', 70), (9, 'Adnan Shar', 'wickets', 4),
-- basketball
(10, 'Mustafa Ilyas', 'points', 24), (10, 'Ali Zafar', 'points', 18), (10, 'Hassan Javed', 'rebounds', 11),
(10, 'Murtaza Khan', 'points', 27),  (10, 'Rohail Asghar', 'rebounds', 9),
-- men's singles (sets_won equals the score)
(13, 'Usman Khalid', 'sets_won', 2), (13, 'Usman Khalid', 'aces', 9), (13, 'Faraz Hussain', 'aces', 2),
(13, 'Faraz Hussain', 'double_faults', 5),
(14, 'Ali Haider', 'sets_won', 2),   (14, 'Ali Haider', 'aces', 6),   (14, 'Omer Javed', 'sets_won', 1),
(15, 'Zain Siddiqui', 'sets_won', 1), (15, 'Saad Mirza', 'sets_won', 2), (15, 'Saad Mirza', 'aces', 11),
(16, 'Hamza Rauf', 'sets_won', 2),   (16, 'Bilal Ahmed', 'sets_won', 1), (16, 'Bilal Ahmed', 'double_faults', 7),
(17, 'Usman Khalid', 'sets_won', 2), (17, 'Usman Khalid', 'aces', 12), (17, 'Hamza Rauf', 'sets_won', 1),
(18, 'Ali Haider', 'sets_won', 2),   (18, 'Ali Haider', 'aces', 8),
-- doubles
(20, 'Talal Ahmed', 'aces', 4), (20, 'Musa Lodhi', 'aces', 3),
(21, 'Junaid Siddiq', 'aces', 5), (21, 'Hamid Qureshi', 'double_faults', 4),
-- team championship (rubbers_won per side never exceed the score)
(23, 'Hasan Abidi', 'rubbers_won', 1), (23, 'Mikail Saeed', 'rubbers_won', 1), (23, 'Areeb Hashmi', 'rubbers_won', 1),
(24, 'Saif Ullah', 'rubbers_won', 1),  (24, 'Ahsan Zubair', 'rubbers_won', 1), (24, 'Saif Ullah', 'aces', 7),
(25, 'Hasan Abidi', 'rubbers_won', 1), (25, 'Saif Ullah', 'rubbers_won', 1),  (25, 'Ali Raza Kazmi', 'rubbers_won', 1),
(26, 'Areeb Hashmi', 'rubbers_won', 1), (26, 'Taha Rizwan', 'rubbers_won', 1), (26, 'Usama Tariq', 'rubbers_won', 1);

INSERT INTO match_stat (match_id, player_id, stat_type, stat_value)
SELECT s.match_id, p.player_id, s.stat_type, s.stat_value
FROM stat_load s JOIN player p ON p.name = s.player;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM match_stat) <> (SELECT COUNT(*) FROM stat_load) THEN
        RAISE EXCEPTION 'Sample data: a stat row names a player that does not exist';
    END IF;
END $$;
DROP TABLE stat_load;
