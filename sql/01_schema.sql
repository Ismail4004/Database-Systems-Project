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
