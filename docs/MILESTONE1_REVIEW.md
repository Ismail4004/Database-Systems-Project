# Milestone 1 Review: Multi-Sport Tournament Management System

CS 341 Database Systems, Fall 2026. Team: Muhammad Ismail (31689), Junaid Ahmed (30715), Omer Qazi (30517).

This reviews `report.pdf` (Milestone 1: ERD, relational schema, normalization, DDL, sample data) against two sources:
- the course brief, `Fall26_CS341_Course Project Details_2.pdf`
- the interview with the IBA tennis coach, [`interview_transcript.md`](interview_transcript.md). Answers are cited as **Q1–Q20**.

**Severity:**
- **High:** will cost marks, or produces wrong data.
- **Med:** a real flaw worth fixing.
- **Low:** polish.

**Every fix is deliberately light.** Changes are new columns, CHECKs, edits to existing triggers and procedures, and two new procedures. There are **no new tables**, so the design stays at 8. The order for applying the fixes is in [`PROJECT_GUIDE.md`](PROJECT_GUIDE.md).

---

## 1. Verdict

The technical work is strong. It already goes well beyond a "first draft of ERD": real constraints, 5 triggers, 3 procedures and 3 views, all running on consistent sample data. Marks are at risk in three areas:

1. **The design doesn't reflect the interview yet.** The coach describes singles, doubles and team events (Q8), knockout draws seeded by ranking (Q8–Q11), a one-match-per-day rest rule (Q14) and umpire-recorded scores (Q15). Milestone 1 has none of these; it is league-only and has no tennis. Section 6 fixes this with columns and two procedures.
2. **There are a handful of logic bugs in the triggers and procedures.** Two of them produce wrong standings or block a normal workflow (section 5).
3. **Most sections of the final report format don't exist yet.** That's expected at Milestone 1; they're listed below so nothing is forgotten.

## 2. What is good (keep it, and explain it in the final report)

- **Sport rules are data, not code.** The points per win, draw and loss and the roster limit live in `sport`. That's why the three tennis events fit in as three rows (section 6).
- **The constraints are thorough.** There are composite PKs; UNIQUE on (sport, team name) and on (team, jersey number); CHECKs on non-negative values, date order, status values and `home <> away`; and `played = won + drawn + lost`.
- **The trigger order is deliberate.** PostgreSQL fires triggers on the same event in **alphabetical order of trigger name**, and the `trg_a_` prefix makes the lock trigger run first. Say this explicitly in the report.
- **The clash checks use correct interval-overlap logic:** `a.start < b.end AND b.start < a.end`.
- **The denormalization is acknowledged.** The trigger-maintained standings in `tournament_team` are named and justified.
- **Everything is consistent.** The ERD, the schema table and the DDL use the same column names in all 8 tables.
- **The interview backs the lock trigger.** The coach says score disputes are rare (Q16), which supports "a completed result is final" (`trg_a_lock_completed_match`).

---

## 3. Coverage against the course requirements

| # | Sev. | Finding | Action |
|---|---|---|---|
| A1 | High | The report must "summarize the interview findings and **how they influenced the proposed system**". Milestone 1 predates the interview and models no tennis. | Apply section 6. Use the filled-in *Interview → design* table in `PROJECT_GUIDE.md` §3 Step 8 for report §2. |
| A2 | High | Submission item 2 is "Proof of interview (**video recording**)". The repo has MP3 audio only. | Record a short video follow-up with the coach, or record any second interview on video. Ask the instructor whether the audio is acceptable. |
| A3 | High | The final report still needs: problem statement and significance; comparison of ≥2 existing apps; use cases per role; wireframes; a flow diagram; how the app connects to PostgreSQL; screen-by-screen SQL and CRUD; team contributions. | See the checklist in `PROJECT_GUIDE.md` §6. |
| A4 | Med | The normalization section *claims* 1NF/2NF/3NF but doesn't *show* it; the format says "show and justify". There is also a hidden non-key dependency inside `tournament_team`: `{won, drawn, lost} → played`. | List the FDs for each table (section 4) and show that every determinant is a key. Then either drop `played` and compute it in `v_points_table`, or keep it and document it next to `points` as intentional, trigger-maintained redundancy. |
| A5 | Low | Crow's Foot: the parent end of each relationship is a single `\|`. Mandatory "exactly one" is drawn `\|\|`, and participation is graded. The diagram is also really a physical schema (types, PK/FK). | Change the parent-end markers to `\|\|` and add the new columns. For the "relational schema using DB Designer or similar" requirement, generate a separate diagram from the finished database with **pgAdmin 4 → ERD Tool** (or dbdiagram.io). |
| A6 | Low | The brief allows 6–8 entities. You have 6 strong entities (sport, team, player, venue, tournament, match) and 2 associative ones (tournament_team, match_stat), which makes 8 tables. | Keep every change at the column level. Itemized expenses (Q4) would need a 9th table, so they stay out of scope (section 6.4). |
| A7 | Low | **Name mismatch:** the transcript calls the coach "Imad", while `intervieweedetails.md` says "Eibad Sarwar". | Confirm the correct name before it goes into the report. |
| A8 | Low | The Milestone 1 scope says "league-style only, knockout not modelled" and "referees are out of scope". The interview contradicts both: knockout is the preferred format (Q9), and umpires record scores (Q15). | Update the scope section to match section 6. |

---

## 4. Functional dependencies (paste-ready for report §5, after the section-6 columns)

| Table | Candidate keys | Non-trivial FDs |
|---|---|---|
| sport | `sport_id`, `name` | `sport_id → name, max_roster, points_win, points_draw, points_loss, allows_draw, match_duration_minutes, score_unit` |
| venue | `venue_id`, `(name, city)` | `venue_id → name, city, capacity, courts, surface` |
| team (entry) | `team_id`, `(sport_id, name)`, `manager_email` | `team_id → sport_id, name, city, manager_name, manager_email` |
| player | `player_id` (`(team_id, jersey_no)` is UNIQUE when numbers are used) | `player_id → team_id, name, dob, position, jersey_no, ranking` |
| tournament | `tournament_id`, `(sport_id, name)` | `tournament_id → sport_id, name, start_date, end_date, status, format, sponsorship_budget, prize_money` |
| tournament_team | `(tournament_id, team_id)` (`(tournament_id, seed)` is UNIQUE when seeded) | `(tournament_id, team_id) → won, drawn, lost, points, seed` (and `played`, see A4) |
| match | `match_id` | `match_id → tournament_id, venue_id, court_no, round_no, home_team_id, away_team_id, match_datetime, home_score, away_score, umpire_name, status` |
| match_stat | `(match_id, player_id, stat_type)` | `(match_id, player_id, stat_type) → stat_value` |

**The argument, step by step:**
- **1NF:** every attribute is atomic, and multiple stats are rows rather than columns. That's also why set-by-set scores like "6-4 3-6 7-5" are **not** stored as a string (section 6.4).
- **2NF:** in the two composite-key tables, no attribute depends on only part of the key.
- **3NF:** apart from the documented derived columns, every determinant is a candidate key, so there are no transitive dependencies. The tables are in fact in **BCNF**.
- **Derived columns:** `tournament_team.points` (and `played`, if you keep it) can be derived from `match` and `sport`. They are kept as trigger-maintained summaries for fast reads.

**Why `manager_email` stays UNIQUE:** each entry has its own contact person. For a singles entry that's the player, for a doubles pair one of the partners, and for a team its manager. Keeping it UNIQUE keeps `manager_email` a candidate key. If you dropped the UNIQUE, `manager_email → manager_name` would become a transitive dependency, which breaks 3NF.

---

## 5. Logic bugs in the DDL, with corrected SQL

The DDL script drops and recreates everything, so **replace the definitions in `sports_management.sql`** rather than writing ALTERs. Add every new procedure to the `DROP PROCEDURE` line at the top. Some snippets below already include the interview rules from section 6; those lines are marked with their question number.

| # | Sev. | Bug | Fix in |
|---|---|---|---|
| B1 | **High** | Scheduling the first fixture **closes registration**. `sp_schedule_match` flips the tournament to `ongoing`, and `sp_register_team` only accepts `upcoming`, so no team can join once one fixture exists. It also blocks making a draw, because a draw needs every entry registered first. | 5.4, 5.5 |
| B2 | **High** | **Deleting a completed match corrupts the standings.** The lock trigger only covers UPDATE, so `DELETE FROM match …` succeeds, its stats cascade away, and `tournament_team` keeps the W/D/L and points. | 5.1 |
| B3 | Med | A match INSERTed directly as `completed` never updates the standings, because that trigger only fires on UPDATE. | 5.3 |
| B4 | Med | `trg_update_standings` is a **BEFORE** trigger that writes to another table. Side effects belong in AFTER triggers. | 5.2 |
| B5 | Med | The clash rule uses a **fixed 3-hour window and allows one match per venue at a time**. That's wrong for tennis, where a venue runs several courts in parallel and a match can go to 3 or 5 sets (Q14). It's also wrong for cricket, where a T20 takes about 3.5 h. | 5.3, section 6 |
| B6 | Med | **Draws are accepted in every sport**, so basketball can end 80–80. Tennis has no draws, and a knockout match always needs a winner. | 5.5, section 6 |
| B7 | Med | The roster limit only checks INSERT, so `UPDATE player SET team_id = …` bypasses it. Two inserts at the same moment can also both see `max - 1` and both succeed. | 5.6 |
| B8 | Med | `max_roster` holds players on the field, not squad size. Football 11 and basketball 5 leave no room for substitutes. | Sample data: football 20, cricket 15, basketball 12; tennis 1/2/6 (section 6) |
| B9 | Low | Nothing ever sets a tournament to `completed`. | 5.7 (new procedure) |
| B10 | Low | A match date isn't checked against the tournament's `start_date` and `end_date`. | 5.3 |
| B11 | Low | Stats can be recorded for scheduled or cancelled matches. `stat_type` is free text, so 'goals', 'Goals' and 'goal' count as three different stats. | 5.8 |
| B12 | Low | `v_upcoming_fixtures` filters on status only, so on 10 Dec it lists 4 matches dated 22 Nov – 3 Dec as "upcoming". It also has an `ORDER BY` inside the view. | 5.9 |
| B13 | Low | **Withdrawing** a team isn't defined. A raw `DELETE FROM tournament_team` would leave its fixtures pointing at an unregistered team. | 5.10 (new procedure) |
| B14 | Low | `match_stat.player_id` is `ON DELETE CASCADE`, so deleting a player silently erases their history and changes the leaderboards. | Use `ON DELETE RESTRICT` |
| B15 | Low | A team's `sport_id` can be changed after registration, which breaks the "same sport" rule. | Leave `sport_id` out of the team UPDATE (guide S4), or block it in a trigger |
| B16 | Low | Smaller items: `v_t_sport` in `fn_validate_match` is declared but never used; the standings only tie-break on `won`; `dob < CURRENT_DATE` in a CHECK isn't immutable (it works, but mention it). | Optional tie-breaker: 5.11 |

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

As a result, a tournament that has completed matches can no longer be deleted, because the cascade hits this trigger. You **cancel** it instead. The coach's remark that disputes are rare (Q16) supports making results final.

### 5.2 B4: standings as an AFTER trigger

The function body stays the same; only the trigger definition changes:

```sql
CREATE TRIGGER trg_update_standings
AFTER UPDATE OF status ON match
FOR EACH ROW
WHEN (OLD.status <> 'completed' AND NEW.status = 'completed')
EXECUTE FUNCTION fn_update_standings();
```

### 5.3 Final `fn_validate_match` (B3, B5, B10, B16 + interview rules Q8, Q9, Q14)

This needs the section-6 columns: `sport.match_duration_minutes`, `venue.courts`, `match.court_no`, `match.round_no` and `tournament.format`.

```sql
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

    -- B3: a new match always starts as 'scheduled' with no score
    IF TG_OP = 'INSERT' AND (NEW.status <> 'scheduled'
                             OR NEW.home_score IS NOT NULL OR NEW.away_score IS NOT NULL) THEN
        RAISE EXCEPTION 'A new match must be scheduled without a score; use sp_record_result';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM tournament_team WHERE tournament_id = NEW.tournament_id AND team_id = NEW.home_team_id)
       OR NOT EXISTS (SELECT 1 FROM tournament_team WHERE tournament_id = NEW.tournament_id AND team_id = NEW.away_team_id) THEN
        RAISE EXCEPTION 'Both entries must be registered in the tournament';
    END IF;

    -- B10: inside the tournament dates
    IF NEW.match_datetime::date NOT BETWEEN v_start AND v_end THEN
        RAISE EXCEPTION 'Match date must be between % and %', v_start, v_end;
    END IF;

    -- B5: the court must exist, and must be free (each match uses its own sport's duration)
    SELECT courts INTO v_courts FROM venue WHERE venue_id = NEW.venue_id;
    IF NEW.court_no > v_courts THEN
        RAISE EXCEPTION 'This venue only has % court(s)', v_courts;
    END IF;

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
    -- Each match blocks the entry for 2 x its duration (play + recovery); this also covers simple overlap.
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

    -- Q8: in a knockout, losers are eliminated, and each entry plays once per round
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

CREATE TRIGGER trg_validate_match
BEFORE INSERT OR UPDATE OF tournament_id, venue_id, court_no, round_no,
                           home_team_id, away_team_id, match_datetime ON match
FOR EACH ROW EXECUTE FUNCTION fn_validate_match();
```

**Indexes.** Replace `idx_match_venue_time` with an index that matches the court-clash query. Also index the team foreign keys, because PostgreSQL doesn't index FK columns automatically:

```sql
CREATE INDEX idx_match_venue_court_time ON match(venue_id, court_no, match_datetime);
CREATE INDEX idx_match_home_team        ON match(home_team_id);
CREATE INDEX idx_match_away_team        ON match(away_team_id);
```

### 5.4 B1: scheduling no longer changes tournament status, and takes a court and a round

```sql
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
    -- No status change here any more: registration stays open until the first result.
END;
$$;
```

### 5.5 B1, B6 + Q15: recording a result needs a winner where required, and names the umpire

```sql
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
    SET home_score = p_home_score, away_score = p_away_score,
        umpire_name = p_umpire, status = 'completed'       -- CHECK rejects a completed match without an umpire (Q15)
    WHERE match_id = p_match_id;                           -- fires trg_update_standings

    UPDATE tournament SET status = 'ongoing'               -- the first result starts the tournament (B1)
    WHERE tournament_id = v_tournament_id AND status = 'upcoming';
END;
$$;
```

### 5.6 B7: roster limit on insert and on moving a player, safe under concurrency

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
        RAISE EXCEPTION 'Entry full: this entry already has the maximum of % player(s)', v_max;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_roster_limit
BEFORE INSERT OR UPDATE OF team_id ON player
FOR EACH ROW EXECUTE FUNCTION fn_check_roster_limit();
```

The same trigger now enforces Q12: a doubles entry holds exactly the 2 partners who chose each other, and the 3rd insert is rejected.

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

### 5.8 B11: stats only for completed matches, from a fixed list of types

In `CREATE TABLE match_stat`, use a CHECK list instead of a new lookup table:

```sql
    player_id   INT NOT NULL REFERENCES player(player_id) ON UPDATE CASCADE ON DELETE RESTRICT,   -- B14
    stat_type   VARCHAR(30) NOT NULL
                CHECK (stat_type IN ('goals', 'assists', 'runs', 'wickets', 'catches', 'points', 'rebounds',
                                     'aces', 'double_faults', 'sets_won', 'rubbers_won')),
```

In `fn_validate_match_stat`, add this before the existing player check:

```sql
    IF NOT EXISTS (SELECT 1 FROM match WHERE match_id = NEW.match_id AND status = 'completed') THEN
        RAISE EXCEPTION 'Stats can only be recorded for a completed match';
    END IF;
```

### 5.9 B12: "upcoming" means upcoming

```sql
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
-- Order in the query instead: SELECT * FROM v_upcoming_fixtures ORDER BY match_datetime;
```

### 5.10 B13: new procedure for withdrawing an entry

```sql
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
```

### 5.11 B16 (optional): score-difference tie-breaker for round robins

Add `score_for INT NOT NULL DEFAULT 0` and `score_against INT NOT NULL DEFAULT 0` to `tournament_team`. In `fn_update_standings`, add these to the two UPDATEs:
- home team: `score_for = score_for + NEW.home_score, score_against = score_against + NEW.away_score`
- away team: `score_for = score_for + NEW.away_score, score_against = score_against + NEW.home_score`

Then rank with this:

```sql
RANK() OVER (PARTITION BY tt.tournament_id
             ORDER BY tt.points DESC, (tt.score_for - tt.score_against) DESC, tt.won DESC) AS position
```

---

## 6. Interview-driven changes for tennis (columns and procedures only; still 8 tables)

### 6.1 How the three tennis events fit without new tables

The coach names three event types: **singles, doubles and team competitions** (Q8). In a doubles event, players **choose their own partners** and the pair enters together (Q12). So a row in `team` is treated as an **entry**:

| Event | `sport` row | `max_roster` | What the entry is | Score means (`score_unit`) |
|---|---|---|---|---|
| Singles | Tennis Singles | 1 | one player | sets won (2–1) |
| Doubles | Tennis Doubles | 2 | the pair the players formed themselves (Q12) | sets won |
| Team | Tennis Team | 6 | a university or club squad (Q2) | rubbers won (2–1) |

Nothing new is needed in the logic. The existing roster trigger enforces "1 player" and "a pair". The existing same-sport check stops a doubles pair from entering a singles draw. Each event gets its own match length (Q14) and its own "no draws" flag. In the report, call the `sport` table "sport / discipline" and `team` "team / entry".

### 6.2 Column changes

| Table | Column | Interview source | Purpose |
|---|---|---|---|
| sport | `allows_draw BOOLEAN NOT NULL DEFAULT TRUE` | Q8 | Tennis matches always have a winner (B6) |
| sport | `match_duration_minutes INT NOT NULL DEFAULT 120 CHECK (match_duration_minutes BETWEEN 15 AND 600)` | Q14: 3 or 5 sets | Court clashes and rest periods use the real match length (B5) |
| sport | `score_unit VARCHAR(20) NOT NULL DEFAULT 'goals' CHECK (score_unit IN ('goals','runs','points','sets','rubbers'))` | Q15 | Says what `home_score` and `away_score` mean for each discipline |
| venue | `courts INT NOT NULL DEFAULT 1 CHECK (courts > 0)` | Q4 (court rental) | A tennis venue runs several matches at once (design assumption) |
| venue | `surface VARCHAR(15) CHECK (surface IN ('synthetic','clay','grass','hard'))` | Q13 | Surface shown with every fixture |
| player | `ranking INT CHECK (ranking > 0)` (NULL = unranked) | Q3, Q11 | Basis for seeding |
| player | `jersey_no` becomes **nullable** | n/a | Tennis players have no shirt numbers; UNIQUE (team_id, jersey_no) still applies when one is given |
| tournament | `format VARCHAR(12) NOT NULL DEFAULT 'round_robin' CHECK (format IN ('round_robin','knockout'))` | Q8–Q10 | Knockout is preferred; round robin is used when entries are few |
| tournament | `sponsorship_budget NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (sponsorship_budget >= 0)` | Q4 | The first step of organizing is fixing the sponsor's budget |
| tournament | `prize_money NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (prize_money >= 0)` and table CHECK `(prize_money <= sponsorship_budget)` | Q4 | All expenses, including the prize money, come out of the budget |
| tournament_team | `seed INT CHECK (seed > 0)` and `UNIQUE (tournament_id, seed)` | Q11 | Draws follow rankings |
| match | `court_no INT NOT NULL DEFAULT 1 CHECK (court_no > 0)` | Q4, B5 | Which court the match is on |
| match | `round_no INT NOT NULL DEFAULT 1 CHECK (round_no > 0)` | Q8 | Knockout round (1 = first round) |
| match | `umpire_name VARCHAR(100)`, plus the completed-match CHECK extended to `… AND umpire_name IS NOT NULL` | Q15 | The umpire records the score, so every result names one |

The extended `match` CHECK:

```sql
    CHECK ((status = 'completed' AND home_score IS NOT NULL AND away_score IS NOT NULL AND umpire_name IS NOT NULL)
           OR (status <> 'completed')),
```

### 6.3 Two new procedures: seeding and the knockout draw (Q5, Q7, Q11)

The coach says draws are prepared **according to rankings** (Q11). At national level they are generated electronically (Q7), while at local level how well a draw is made depends on how experienced the organizer is (Q5). These two procedures let the database make that draw.

```sql
-- Seeds every entry by its best-ranked player (unranked entries go last)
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

-- Makes round 1 of a knockout: seed 1 v last seed, seed 2 v second-last, ...
-- Matches fill the venue's courts, then move to the next time slot.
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

    -- Q9: if the entries can't make a clean knockout draw, the organizer uses round robin instead
    SELECT COUNT(*) INTO v_entries FROM tournament_team WHERE tournament_id = p_tournament_id;
    IF v_entries < 4 OR (v_entries & (v_entries - 1)) <> 0 THEN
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
```

**Later rounds:** the admin schedules them on the Fixtures screen with `round_no = 2, 3, …`. The trigger guarantees that only winners advance and that nobody plays twice in a round. For a correctly seeded bracket, pair the winner of round-1 match *k* with the winner of match *(m + 1 − k)*, where *m* is the number of matches in the round. That way seeds 1 and 2 can only meet in the final. An optional `sp_next_round` procedure could automate this the same way.

### 6.4 Out of scope (state these as limitations in the report)

| From the interview | Why it's left out |
|---|---|
| Itemized expenses: court rental, officials' fees, balls, trophies (Q4) | It needs an expense table, which would make 9 tables. Only the budget and prize totals are stored. |
| Point-by-point score sheets (Q15) | The final score is stored as sets or rubbers won. A string like "6-4 3-6 7-5" would break 1NF, and a set table would make 9 tables. |
| Byes for knockout draws of 5–7, 9–15 … entries | Following Q9, those tournaments use round robin instead. |
| Rest periods for one person across different events (Q14) | A player entering both singles and doubles exists once per entry, so the system can't link the two. The rest rule is enforced per entry. |
| Surface per court (Q13) | Surface is stored per venue. |
| Men's and women's categories (Q10) | The coach says the format depends on the number of entries, not the category. The category goes in the tournament name (e.g. "IBA Open – Women's Singles"). |
| Live links to federation rankings (Q3, Q11) | Rankings are entered by hand in `player.ranking`. |

---

## 7. Sample data

All the data is **simulated**: you invent it, and nobody waits for real matches. What matters is that it is **internally consistent** and **looks current on presentation day**.

| # | Sev. | Problem | Fix |
|---|---|---|---|
| C1 | Med | Cricket match 4 is recorded as **1–0**, yet Babar Hashmi alone scored 78 runs and Junaid Rao 41. Scores have no defined meaning per sport. | Use `sport.score_unit` and realistic scores: cricket 165–142, football 2–1, basketball 78–71, tennis 2–1 (sets or rubbers). A side's player stats should never add up to more than its score. |
| C2 | Med | By demo day the 4 "scheduled" fixtures are in the past, and the Sindh T20 Cup (ends 10 Dec) is still open. | Write dates **relative to `CURRENT_DATE`** (e.g. `(CURRENT_DATE - 7) + TIME '18:00'`), so there are always past results and upcoming fixtures. |
| C3 | Low | 2–3 players per team is too thin to demo, and nothing shows tennis. | Use 6–8 players per squad, plus three tennis tournaments: a ranked **singles knockout** with 8 entries drawn by `sp_make_knockout_draw`, a **doubles round robin** with 3 pairs (Q9: too few for a knockout), and a **team round robin** with 4 university squads. The recipe is in `PROJECT_GUIDE.md` §3 Step 4. |

---

## 8. Changes at a glance

- **Fix first (High):** B1, B2, A1 (section 6), A2 (interview video).
- **Then (Med):** B3–B8, C1, C2, A4 (FDs).
- **If time allows (Low):** B9–B16, C3, A5, A7, A8.
- **Database objects after the changes:**
  - 8 tables
  - **5 triggers:** `trg_roster_limit`, `trg_validate_match`, `trg_a_lock_completed_match`, `trg_update_standings`, `trg_validate_match_stat`
  - **7 procedures:** `sp_register_team`, `sp_withdraw_team`, `sp_seed_entries`, `sp_make_knockout_draw`, `sp_schedule_match`, `sp_record_result`, `sp_complete_tournament`
  - 3 views
  - 5 indexes
