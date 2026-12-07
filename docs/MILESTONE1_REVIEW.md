# Milestone 1 Review: Multi-Sport Tournament Management System

CS 341 Database Systems, Fall 2026. Team: Muhammad Ismail (31689), Junaid Ahmed (30715), Omer Qazi (30517).

This reviews `report.pdf` (Milestone 1: ERD, relational schema, normalization, DDL, sample data) against the course brief (`Fall26_CS341_Course Project Details_2.pdf`) and the interview with the tennis coach (`intervieweedetails.md`, `interviewaudio.mpeg`).

Severity:
- **High**: will cost marks or produces wrong data.
- **Med**: a real flaw worth fixing.
- **Low**: polish.

Every fix below is deliberately **light**. Changes are new columns, CHECKs and edits to existing triggers and procedures, never new tables, so the design stays at 8 tables. The step-by-step order for applying them is in [`PROJECT_GUIDE.md`](PROJECT_GUIDE.md).

---

## 1. Verdict

The technical work is strong. It already goes beyond a "first draft of ERD": the DDL runs real constraints, 5 triggers, 3 procedures and 3 views on top of consistent sample data. Marks are at risk in three areas:

1. **The design shows no influence from the interview.** The interviewee is a tennis coach, and tennis doesn't appear anywhere in the system.
2. **There are a handful of logic bugs in the triggers and procedures.** Two of them produce wrong standings or block a normal workflow.
3. **Most sections of the final report format don't exist yet.** That's expected at Milestone 1, but they are listed here so nothing is forgotten.

## 2. What is good (keep it, and explain it in the final report)

- **Sport rules are data, not code.** Points per win, draw and loss and the roster limit live in `sport`. That is why adding tennis is cheap, and it's a good design argument for the report.
- **Constraints are thorough.** The schema has composite PKs, UNIQUE on (sport, team name) and (team, jersey number), CHECKs on non-negative values, date order, status values and `home <> away`, plus `played = won + drawn + lost`.
- **The trigger order is deliberate.** PostgreSQL fires triggers on the same event in **alphabetical order of trigger name**, and the `trg_a_` prefix makes the lock trigger run first. Say this explicitly in the report; it shows you understand trigger execution.
- **The clash checks use correct interval-overlap logic**: `a.start < b.end AND b.start < a.end`.
- **The denormalization is acknowledged.** The trigger-maintained standings in `tournament_team` are called out and justified.
- **Everything is consistent.** The ERD, the schema table and the DDL agree on every column name in all 8 tables.

---

## 3. Coverage against the course requirements

| # | Sev. | Finding | Action |
|---|---|---|---|
| A1 | High | The interviewee is a tennis coach, but tennis isn't modelled and there's no "interview findings" section. The report format requires you to "summarize the interview findings and **how they influenced the proposed system**". | Add tennis using the light changes in section 6, and fill in the *Interview → design* table in `PROJECT_GUIDE.md` from the transcript. |
| A2 | High | Submission item 2 is "Proof of interview (**video recording**)". The repo only has MP3 audio. | Record a short video follow-up with the coach, or record the planned second interview on video. Ask the instructor whether the audio is acceptable. |
| A3 | High | The final report still needs: problem statement and significance; comparison of ≥2 existing apps; use cases per role; wireframes; a flow diagram; how the app connects to PostgreSQL; screen-by-screen SQL and CRUD; team contributions. | The checklist is in `PROJECT_GUIDE.md`. |
| A4 | Med | The normalization section *claims* 1NF/2NF/3NF but doesn't *show* it, and the format says "show and justify". There's also a hidden non-key dependency: `{won, drawn, lost} → played` inside `tournament_team`. | List the functional dependencies (FDs) for each table (section 4) and show that every determinant is a key. Then either drop `played` and compute it in `v_points_table`, or keep it and list it next to `points` as intentional, trigger-maintained redundancy. |
| A5 | Low | Crow's Foot notation: the parent end of each relationship is drawn as a single `\|`. "Exactly one" (mandatory) is `\|\|`, and participation is graded. The diagram is also really a physical schema (data types, PK/FK). | Change the parent-end markers to `\|\|`. For the "relational schema using DB Designer or similar" requirement, generate a separate diagram from the finished database with **pgAdmin 4 → ERD Tool** or dbdiagram.io. |
| A6 | Low | The brief allows 6–8 entities. You have 6 strong entities (sport, team, player, venue, tournament, match) and 2 associative ones (tournament_team, match_stat), which makes 8 tables. | Keep every change at the column level so you stay inside the limit. |

---

## 4. Functional dependencies (paste-ready for report section 5)

| Table | Candidate keys | Non-trivial FDs |
|---|---|---|
| sport | `sport_id`, `name` | `sport_id → name, max_roster, points_win, points_draw, points_loss, allows_draw, match_duration_minutes, score_unit` |
| venue | `venue_id`, `(name, city)` | `venue_id → name, city, capacity, courts` |
| team | `team_id`, `(sport_id, name)`, `manager_email` | `team_id → sport_id, name, city, manager_name, manager_email` |
| player | `player_id`, `(team_id, jersey_no)` | `player_id → team_id, name, dob, position, jersey_no` |
| tournament | `tournament_id`, `(sport_id, name)` | `tournament_id → sport_id, name, start_date, end_date, status` |
| tournament_team | `(tournament_id, team_id)` | `(tournament_id, team_id) → won, drawn, lost, points` (and `played`, see A4) |
| match | `match_id` | `match_id → tournament_id, venue_id, court_no, home_team_id, away_team_id, match_datetime, home_score, away_score, status` |
| match_stat | `(match_id, player_id, stat_type)` | `(match_id, player_id, stat_type) → stat_value` |

The argument, step by step:
- **1NF:** every attribute is atomic, and multiple stats are stored as rows.
- **2NF:** in the two composite-key tables, no attribute depends on only part of the key.
- **3NF:** apart from the documented derived columns, every determinant is a candidate key. So there are no transitive dependencies, and the tables are in fact in **BCNF**.
- **Derived columns:** `tournament_team.points` (and `played`, if kept) are derivable from `match` and `sport`. They are kept as trigger-maintained summaries for fast reads, which is the deliberate denormalization.

---

## 5. Logic bugs in the DDL, with corrected SQL

The DDL script drops and recreates everything, so **replace the definitions in `sports_management.sql`** rather than running ALTERs. Add the new procedures to the `DROP PROCEDURE` line at the top.

| # | Sev. | Bug | Fix in |
|---|---|---|---|
| B1 | **High** | Scheduling the first fixture **closes registration**. `sp_schedule_match` flips the tournament to `ongoing`, and `sp_register_team` only accepts `upcoming`. After one fixture is scheduled, no other team can join. | 5.4, 5.5 |
| B2 | **High** | **Deleting a completed match corrupts the standings.** The lock trigger is UPDATE-only, so `DELETE FROM match …` succeeds, its stats cascade away, and `tournament_team` keeps the W/D/L and points. | 5.1 |
| B3 | Med | A match INSERTed directly with `status = 'completed'` never updates the standings, because that trigger is UPDATE-only. | 5.3 |
| B4 | Med | `trg_update_standings` is a **BEFORE** trigger that writes to another table. Side effects belong in AFTER triggers, which only fire once the row change is final. | 5.2 |
| B5 | Med | The clash rule uses a **fixed 3-hour window and one match per venue**. That's wrong for tennis, where one venue runs several courts in parallel, and for cricket, where a T20 takes about 3.5 h. | 5.3, section 6 |
| B6 | Med | **Draws are accepted in every sport.** Basketball can be recorded as 80–80, and tennis has no draws at all. | 5.5, section 6 |
| B7 | Med | The roster limit only checks INSERT, so `UPDATE player SET team_id = …` bypasses it. Two simultaneous inserts can also both see a count of `max-1` and both succeed. | 5.6 |
| B8 | Med | `max_roster` holds players on the field, not squad size. Football 11 and basketball 5 leave no room for substitutes. | Sample data: football 20, cricket 15, basketball 12, tennis 6 |
| B9 | Low | Nothing ever sets a tournament to `completed`. | 5.7 (new procedure) |
| B10 | Low | A match date isn't checked against the tournament's `start_date` and `end_date`. | 5.3 |
| B11 | Low | Stats can be recorded for scheduled or cancelled matches. `stat_type` is free text, so 'goals', 'Goals' and 'goal' become three different stats in `v_top_performers`. | 5.8 |
| B12 | Low | `v_upcoming_fixtures` filters on status only, so on 10 Dec it lists 4 matches dated 22 Nov – 3 Dec as "upcoming". It also has an `ORDER BY` inside the view, which isn't guaranteed to survive outer queries. | 5.9 |
| B13 | Low | **Withdrawing** a team isn't defined. A raw `DELETE FROM tournament_team` would leave its fixtures pointing at an unregistered team. | 5.10 (new procedure) |
| B14 | Low | `player → match_stat` is `ON DELETE CASCADE`, so deleting a player silently erases their history and changes the leaderboards. | Use `ON DELETE RESTRICT` on `match_stat.player_id` |
| B15 | Low | A team's `sport_id` can be updated after it has registered, which breaks the "same sport" rule. | Never include `sport_id` in the team UPDATE (see the guide, S4), or block it in a trigger |
| B16 | Low | Smaller items: the variable `v_t_sport` in `fn_validate_match` is declared but unused; the standings only tie-break on `won`; `dob < CURRENT_DATE` in a CHECK isn't immutable (it works, but mention it); the UNIQUE `manager_email` means one person can't manage two teams, so state that as a business rule. | Optional: 5.11 |

### 5.1 B2: block deleting a completed match, too

```sql
CREATE FUNCTION fn_lock_completed_match() RETURNS TRIGGER AS $$
BEGIN
    IF OLD.status = 'completed' THEN
        RAISE EXCEPTION 'A completed match cannot be modified or deleted';
    END IF;
    IF TG_OP = 'DELETE' THEN
        RETURN OLD;   -- NEW is NULL in a DELETE trigger; returning it would silently cancel EVERY delete
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_a_lock_completed_match
BEFORE UPDATE OR DELETE ON match
FOR EACH ROW EXECUTE FUNCTION fn_lock_completed_match();
```

A consequence to state in the report: a tournament that has completed matches can no longer be deleted, because the cascade hits this trigger. Such tournaments are **cancelled** instead.

### 5.2 B4: standings as an AFTER trigger

The function body stays the same; only the trigger definition changes:

```sql
CREATE TRIGGER trg_update_standings
AFTER UPDATE OF status ON match
FOR EACH ROW
WHEN (OLD.status <> 'completed' AND NEW.status = 'completed')
EXECUTE FUNCTION fn_update_standings();
```

### 5.3 B3, B5, B10, B16: match validation with courts, per-sport duration and tournament dates

This needs the new columns from section 6 (`sport.match_duration_minutes`, `venue.courts`, `match.court_no`).

```sql
CREATE FUNCTION fn_validate_match() RETURNS TRIGGER AS $$
DECLARE
    v_start    DATE;
    v_end      DATE;
    v_duration INT;
    v_courts   INT;
BEGIN
    SELECT t.start_date, t.end_date, s.match_duration_minutes
      INTO v_start, v_end, v_duration
    FROM tournament t JOIN sport s ON s.sport_id = t.sport_id
    WHERE t.tournament_id = NEW.tournament_id;

    -- B3: a new match always starts as 'scheduled' with no score
    IF TG_OP = 'INSERT' AND (NEW.status <> 'scheduled'
                             OR NEW.home_score IS NOT NULL OR NEW.away_score IS NOT NULL) THEN
        RAISE EXCEPTION 'A new match must be scheduled without a score; use sp_record_result';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM tournament_team WHERE tournament_id = NEW.tournament_id AND team_id = NEW.home_team_id)
       OR NOT EXISTS (SELECT 1 FROM tournament_team WHERE tournament_id = NEW.tournament_id AND team_id = NEW.away_team_id) THEN
        RAISE EXCEPTION 'Both teams must be registered in the tournament';
    END IF;

    -- B10: the match must fall inside the tournament dates
    IF NEW.match_datetime::date NOT BETWEEN v_start AND v_end THEN
        RAISE EXCEPTION 'Match date must be between % and %', v_start, v_end;
    END IF;

    -- B5: the court must exist at this venue
    SELECT courts INTO v_courts FROM venue WHERE venue_id = NEW.venue_id;
    IF NEW.court_no > v_courts THEN
        RAISE EXCEPTION 'This venue only has % court(s)', v_courts;
    END IF;

    -- B5: same venue + same court + overlapping time (each match uses its own sport's duration)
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

    -- A team cannot play two overlapping matches anywhere
    IF EXISTS (
        SELECT 1
        FROM match m
        JOIN tournament t2 ON t2.tournament_id = m.tournament_id
        JOIN sport s2      ON s2.sport_id = t2.sport_id
        WHERE m.status <> 'cancelled'
          AND m.match_id IS DISTINCT FROM NEW.match_id
          AND (m.home_team_id IN (NEW.home_team_id, NEW.away_team_id)
               OR m.away_team_id IN (NEW.home_team_id, NEW.away_team_id))
          AND m.match_datetime < NEW.match_datetime + make_interval(mins => v_duration)
          AND NEW.match_datetime < m.match_datetime + make_interval(mins => s2.match_duration_minutes)
    ) THEN
        RAISE EXCEPTION 'A team already has a match at that time';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_match
BEFORE INSERT OR UPDATE OF tournament_id, venue_id, court_no, home_team_id, away_team_id, match_datetime ON match
FOR EACH ROW EXECUTE FUNCTION fn_validate_match();
```

Replace `idx_match_venue_time` with an index matching the new clash query, and index the team foreign keys (PostgreSQL does not index FK columns automatically):

```sql
CREATE INDEX idx_match_venue_court_time ON match(venue_id, court_no, match_datetime);
CREATE INDEX idx_match_home_team        ON match(home_team_id);
CREATE INDEX idx_match_away_team        ON match(away_team_id);
```

### 5.4 B1: scheduling no longer changes tournament status, and it takes a court

```sql
CREATE PROCEDURE sp_schedule_match(p_tournament_id INT, p_venue_id INT, p_home INT, p_away INT,
                                   p_datetime TIMESTAMP, p_court_no INT DEFAULT 1)
LANGUAGE plpgsql AS $$
DECLARE
    v_status VARCHAR(15);
BEGIN
    SELECT status INTO v_status FROM tournament WHERE tournament_id = p_tournament_id;
    IF v_status IS NULL OR v_status IN ('completed', 'cancelled') THEN
        RAISE EXCEPTION 'Matches cannot be scheduled for this tournament';
    END IF;

    INSERT INTO match (tournament_id, venue_id, home_team_id, away_team_id, match_datetime, court_no)
    VALUES (p_tournament_id, p_venue_id, p_home, p_away, p_datetime, p_court_no);
    -- No status change here any more: registration stays open until the first result is recorded.
END;
$$;
```

### 5.5 B1 and B6: recording a result starts the tournament and respects "no draws"

```sql
CREATE PROCEDURE sp_record_result(p_match_id INT, p_home_score INT, p_away_score INT)
LANGUAGE plpgsql AS $$
DECLARE
    v_tournament_id INT;
    v_allows_draw   BOOLEAN;
    v_sport         VARCHAR(50);
BEGIN
    SELECT m.tournament_id, s.allows_draw, s.name
      INTO v_tournament_id, v_allows_draw, v_sport
    FROM match m
    JOIN tournament t ON t.tournament_id = m.tournament_id
    JOIN sport s      ON s.sport_id = t.sport_id
    WHERE m.match_id = p_match_id AND m.status = 'scheduled';

    IF v_tournament_id IS NULL THEN
        RAISE EXCEPTION 'Match not found or not in scheduled state';
    END IF;
    IF p_home_score = p_away_score AND NOT v_allows_draw THEN
        RAISE EXCEPTION 'A % match cannot end in a draw', v_sport;
    END IF;

    UPDATE match
    SET home_score = p_home_score, away_score = p_away_score, status = 'completed'
    WHERE match_id = p_match_id;                       -- fires trg_update_standings

    UPDATE tournament SET status = 'ongoing'           -- first result starts the tournament (B1)
    WHERE tournament_id = v_tournament_id AND status = 'upcoming';
END;
$$;
```

### 5.6 B7: roster limit on INSERT and on moving a player, safe under concurrency

```sql
CREATE FUNCTION fn_check_roster_limit() RETURNS TRIGGER AS $$
DECLARE
    v_max   INT;
    v_count INT;
BEGIN
    -- FOR UPDATE locks the team row, so two concurrent inserts for the same team run one after the other
    SELECT s.max_roster INTO v_max
    FROM team t JOIN sport s ON s.sport_id = t.sport_id
    WHERE t.team_id = NEW.team_id
    FOR UPDATE OF t;

    SELECT COUNT(*) INTO v_count
    FROM player
    WHERE team_id = NEW.team_id AND player_id <> NEW.player_id;

    IF v_count >= v_max THEN
        RAISE EXCEPTION 'Roster full: this team already has the maximum of % players', v_max;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_roster_limit
BEFORE INSERT OR UPDATE OF team_id ON player
FOR EACH ROW EXECUTE FUNCTION fn_check_roster_limit();
```

This makes a good OLTP talking point: without the row lock, two managers adding a player at the same moment could both pass the check.

### 5.7 B9: new procedure that completes a tournament

```sql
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
```

### 5.8 B11: stats only for completed matches, from a fixed list of stat types

In `CREATE TABLE match_stat`, use a CHECK list instead of a new lookup table:

```sql
    stat_type   VARCHAR(30) NOT NULL
                CHECK (stat_type IN ('goals', 'assists', 'runs', 'wickets', 'catches',
                                     'points', 'rebounds', 'aces', 'sets_won', 'rubbers_won')),
```

In `fn_validate_match_stat`, add this before the existing player check:

```sql
    IF NOT EXISTS (SELECT 1 FROM match WHERE match_id = NEW.match_id AND status = 'completed') THEN
        RAISE EXCEPTION 'Stats can only be recorded for a completed match';
    END IF;
```

### 5.9 B12: upcoming really means upcoming

```sql
CREATE VIEW v_upcoming_fixtures AS
SELECT m.match_id, m.tournament_id, t.name AS tournament, s.name AS sport, m.match_datetime,
       h.name AS home_team, a.name AS away_team, v.name AS venue, m.court_no, v.city
FROM match m
JOIN tournament t ON t.tournament_id = m.tournament_id
JOIN sport s      ON s.sport_id = t.sport_id
JOIN team h       ON h.team_id = m.home_team_id
JOIN team a       ON a.team_id = m.away_team_id
JOIN venue v      ON v.venue_id = m.venue_id
WHERE m.status = 'scheduled'
  AND m.match_datetime >= LOCALTIMESTAMP;
-- Order in the query instead: SELECT * FROM v_upcoming_fixtures ORDER BY match_datetime;
```

### 5.10 B13: new procedure for withdrawing a team

```sql
CREATE PROCEDURE sp_withdraw_team(p_tournament_id INT, p_team_id INT)
LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM tournament WHERE tournament_id = p_tournament_id AND status = 'upcoming') THEN
        RAISE EXCEPTION 'Teams can only withdraw before the tournament starts';
    END IF;
    IF EXISTS (SELECT 1 FROM match
               WHERE tournament_id = p_tournament_id AND status <> 'cancelled'
                 AND p_team_id IN (home_team_id, away_team_id)) THEN
        RAISE EXCEPTION 'Cancel this team''s fixtures before withdrawing it';
    END IF;
    DELETE FROM tournament_team WHERE tournament_id = p_tournament_id AND team_id = p_team_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Team is not registered in this tournament';
    END IF;
END;
$$;
```

### 5.11 B16 (optional): score-difference tie-breaker

Add `score_for INT NOT NULL DEFAULT 0` and `score_against INT NOT NULL DEFAULT 0` to `tournament_team`. In `fn_update_standings`, add these to the two UPDATEs:
- home team: `score_for = score_for + NEW.home_score, score_against = score_against + NEW.away_score`
- away team: `score_for = score_for + NEW.away_score, score_against = score_against + NEW.home_score`

Then rank with this:

```sql
RANK() OVER (PARTITION BY tt.tournament_id
             ORDER BY tt.points DESC, (tt.score_for - tt.score_against) DESC, tt.won DESC) AS position
```

---

## 6. Tennis via light changes (columns only, still 8 tables)

| Table | New column | Purpose |
|---|---|---|
| sport | `allows_draw BOOLEAN NOT NULL DEFAULT TRUE` | Tennis and basketball can't end level (B6) |
| sport | `match_duration_minutes INT NOT NULL DEFAULT 120 CHECK (match_duration_minutes BETWEEN 15 AND 600)` | Replaces the fixed 3-hour clash window (B5) |
| sport | `score_unit VARCHAR(20) NOT NULL DEFAULT 'goals' CHECK (score_unit IN ('goals','runs','points','rubbers'))` | Says what `home_score`/`away_score` mean for each sport (C1); the UI uses it as a label |
| venue | `courts INT NOT NULL DEFAULT 1 CHECK (courts > 0)` | A tennis complex runs several matches at once |
| match | `court_no INT NOT NULL DEFAULT 1 CHECK (court_no > 0)` | Which court the match is on; the clash is per court (B5) |

Tennis row:

```sql
INSERT INTO sport (name, max_roster, points_win, points_draw, points_loss,
                   allows_draw, match_duration_minutes, score_unit)
VALUES ('Tennis', 6, 2, 0, 0, FALSE, 180, 'rubbers');
```

**Modelling decision:** tennis is modelled as **team ties**, like an inter-university championship. Each tie is, for example, 2 singles and 1 doubles "rubber", so a score is rubbers won (2–1, 3–0). Individual singles draws, knockout brackets and set-by-set scores are **out of scope**; list them under limitations. Tennis stat types: `aces`, `sets_won`, `rubbers_won`.

Anything else the coach describes (age or gender categories, seeding, court booking, umpires) is added **only if the transcript supports it**, and as columns or CHECKs. See the *Interview → design* table in `PROJECT_GUIDE.md`.

---

## 7. Sample data

All the data is **simulated**: you invent it, and nobody waits for real matches. What matters is that the simulated data is **internally consistent** and **looks current on presentation day**.

| # | Sev. | Problem | Fix |
|---|---|---|---|
| C1 | Med | Cricket match 4 is recorded as **1–0**, yet Babar Hashmi alone scored 78 runs and Junaid Rao 41. The score has no defined meaning for each sport. | Use `sport.score_unit`, then realistic scores (cricket 165–142, football 2–1, basketball 78–71, tennis 2–1), with each team's stats adding up to no more than its score. |
| C2 | Med | By demo day the 4 "scheduled" fixtures are in the past, and the Sindh T20 Cup (ends 10 Dec) is still open. | Write dates **relative to `CURRENT_DATE`** (e.g. `(CURRENT_DATE - 7) + TIME '18:00'`) so the data always has past results and upcoming fixtures, whenever the presentation happens. |
| C3 | Low | 2–3 players per team is too thin for a demo. A full roster can't be demonstrated either: with football at 11, you'd need 9 more inserts. | Use 6–8 players per team, and add a tennis tournament: 4 university teams at an IBA venue with several courts. Use a tennis team (max 6) to demo "roster full". |

A recipe that loads the data in the right order is in `PROJECT_GUIDE.md`, step 4.

---

## 8. Changes at a glance

- **Fix first (High):** B1, B2, A1 (tennis), A2 (interview video).
- **Then (Med):** B3–B8, C1, C2, A4 (FDs).
- **If time allows (Low):** B9–B16, C3, A5.
- **Database objects after the fixes:**
  - 8 tables
  - 5 triggers: `trg_roster_limit`, `trg_validate_match`, `trg_a_lock_completed_match`, `trg_update_standings`, `trg_validate_match_stat`
  - **5 procedures**: `sp_register_team`, `sp_withdraw_team`, `sp_schedule_match`, `sp_record_result`, `sp_complete_tournament`
  - 3 views
  - 5 indexes
