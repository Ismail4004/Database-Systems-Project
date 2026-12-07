# Project Reference Guide: Multi-Sport Tournament Management System

CS 341 Database Systems, Fall 2026. **Final submission: 10 Dec 2026 (no extensions).**

This guide covers everything from the reviewed Milestone 1 to submission. **The database is what gets graded**, so most of the guide is about the database. The app only has to be **presentable and working**; keep it minimal.

Read [`MILESTONE1_REVIEW.md`](MILESTONE1_REVIEW.md) first. This guide refers to its findings by number (B1, C2, …).

---

## 0. Suggested order

1. **Database** (§3): fix the schema, add tennis, write the sample data and tests. **Freeze the schema before anyone builds screens**, because everything else depends on it.
2. **Screens and their SQL** (§4): the queries are written here already; each member wires up their own screens.
3. **Minimal app** (§5), built in parallel with the report research.
4. **Report** (§6), assembled in the official order.
5. **Demo video and packaging** (§7).

## 1. Who does what

Every member owns part of the **database**, because that's what's graded and there are marks for individual contribution. Each member also owns the screens that use their objects, and writes the report text for both.

| Member | Database ownership | Screens (§4) | Other |
|---|---|---|---|
| **A** | Tables and constraints, tennis columns, sample data, FDs and normalization, ERD fixes | S3 Venues, S4 Teams, S5 Roster | Report §4–5 (data model, schema) |
| **B** | The 5 triggers plus their tests in `tests.sql` | S7 Fixtures, S8 Record result | App skeleton (§5), demo video |
| **C** | The 5 procedures and 3 views plus their tests | S1 Role select, S2 Dashboard, S6 Tournaments, S9 Leaderboards | Interview, app comparison, business rules, use cases, report assembly |

Put names against A, B and C yourselves. **Commit from your own GitHub account**, so the history shows who did what.

## 2. Repo layout

```
Database-Systems-Project/
├── sql/
│   ├── sports_management.sql   # schema: tables, constraints, indexes, triggers, procedures, views
│   ├── sample_data.sql         # simulated data, loaded through the procedures
│   └── tests.sql               # proves every rule: one pass case + one rejected case each
├── server/                     # Express + pg (thin)
├── client/                     # React + Vite (thin)
├── docs/                       # this guide, the review, interview transcript
├── report/                     # diagrams, screenshots, report source
├── README.md                   # how to run (needed for the code ZIP)
└── .gitignore                  # node_modules/, .env
```

---

## 3. Database (graded core)

### Step 1: Local database setup

PostgreSQL 18 and pgAdmin 4 are installed at `C:\Program Files\PostgreSQL\18`. Rebuild from scratch every time you change the schema; never patch a live database by hand.

```bash
# Git Bash (in PowerShell, put & before the quoted path)
PSQL="/c/Program Files/PostgreSQL/18/bin/psql.exe"
"$PSQL" -U postgres -c "DROP DATABASE IF EXISTS tournament_db" -c "CREATE DATABASE tournament_db"
"$PSQL" -U postgres -d tournament_db -v ON_ERROR_STOP=1 -f sql/sports_management.sql -f sql/sample_data.sql
"$PSQL" -U postgres -d tournament_db -f sql/tests.sql
```

`ON_ERROR_STOP=1` makes psql stop at the first error instead of carrying on with half a schema. In pgAdmin, the same steps are: right-click Databases → Create, then Query Tool → open the file → Execute.

### Step 2: Apply the review fixes to `sql/sports_management.sql`

Start from the Milestone 1 DDL (report Appendix A) and apply the fixes in this order. Every snippet is in the review, §5–6.

- [ ] **New columns (§6 of the review).**
  - `sport`: `allows_draw`, `match_duration_minutes`, `score_unit`
  - `venue`: `courts`
  - `match`: `court_no`
- [ ] **`match_stat` (B11, B14).** Add a CHECK list on `stat_type`, and change `player_id` to `ON DELETE RESTRICT`.
- [ ] **Optional `tournament_team` columns (B16).** Add `score_for` and `score_against`.
- [ ] **A4: decide on `played`.** Either drop it and compute `won + drawn + lost` in `v_points_table`, or keep it and document it as derived.
- [ ] **B7.** Replace `fn_check_roster_limit` and `trg_roster_limit`: they now fire on `INSERT OR UPDATE OF team_id` and use `FOR UPDATE`.
- [ ] **B3, B5, B10.** Replace `fn_validate_match` and `trg_validate_match` (courts, per-sport duration, tournament dates, insert-as-scheduled).
- [ ] **B2.** Replace `fn_lock_completed_match` and its trigger: `BEFORE UPDATE OR DELETE`, and `RETURN OLD` on delete.
- [ ] **B4.** Make `trg_update_standings` an AFTER trigger.
- [ ] **B11.** Add the completed-match check to `fn_validate_match_stat`.
- [ ] **B1.** Replace `sp_schedule_match` (no status flip, new `p_court_no` parameter).
- [ ] **B1, B6.** Replace `sp_record_result` (flips to ongoing, no draws where they aren't allowed).
- [ ] **B9, B13.** Add `sp_complete_tournament` and `sp_withdraw_team`.
- [ ] **B12.** Replace `v_upcoming_fixtures`.
- [ ] **Indexes.** Swap `idx_match_venue_time` for `idx_match_venue_court_time`, and add `idx_match_home_team` and `idx_match_away_team`.
- [ ] **DROP lines at the top.** Add `sp_withdraw_team` and `sp_complete_tournament` to the `DROP PROCEDURE` line.
- [ ] **Rebuild (Step 1).** The script must run top to bottom with no errors.

### Step 3: Normalization write-up

Copy the FD table from the review, §4, into report §5. For each table, write one line per normal form:
- **1NF:** atomic values, no repeating groups.
- **2NF:** no partial dependency. This only matters for `tournament_team` and `match_stat`, the composite-key tables.
- **3NF:** no transitive dependency, because every determinant is a candidate key. The tables are in fact in BCNF.

Then add one paragraph on the **intentional redundancy**: `points` (and `played`, if kept) are derivable from `match` and `sport`. They are kept as trigger-maintained summaries for fast reads, and are protected by `CHECK (played = won + drawn + lost)` and by `trg_update_standings`.

### Step 4: Simulated sample data (`sql/sample_data.sql`)

The data is invented. What matters is that it is **consistent** and **always looks current**.

**Rules for the data:**
1. **Dates relative to `CURRENT_DATE`**, so the data looks right whenever the presentation happens. For example: `(CURRENT_DATE - 7) + TIME '18:00'` is last week, and `(CURRENT_DATE + 3) + TIME '16:00'` is in 3 days.
2. **Scores that match `score_unit`.** Football 2–1 (goals), cricket 165–142 (runs), basketball 78–71 (points), tennis 2–1 (rubbers). A team's player stats must not exceed its score; for example, the goals scored by a team's players add up to the team's score.
3. **Load through the procedures** (`CALL sp_register_team`, `sp_schedule_match`, `sp_record_result`, `sp_complete_tournament`), never with raw INSERTs into `tournament_team` or `match`. That way the sample data itself proves the triggers work.
4. **Insert every tournament as `upcoming`** (the default) and let the procedures move it along.
5. **Cover every state.** Use one **completed** tournament (all results in, then `sp_complete_tournament`), one **ongoing** tournament (past results plus future fixtures) and one **upcoming** tournament (teams registered, a couple of fixtures scheduled, no results yet; this shows that the B1 fix keeps registration open).
6. **Sizes.** Use 6–8 players per team and 3–4 teams per tournament. Give one tennis team **5 of its 6** players, so the demo can show the roster filling up and the 7th insert being rejected.
7. **Fixed IDs.** IDs are predictable because the database is rebuilt from scratch every time. Keep the insert order fixed and write each ID in a comment. Note that subqueries are **not allowed inside `CALL` arguments**, so use the literal IDs.

**Shape of the file (tennis part shown in full; follow the same pattern for the other sports):**

```sql
-- CS 341 | Sample data (simulated). Rebuild the DB, then run this file.

INSERT INTO sport (name, max_roster, points_win, points_draw, points_loss,
                   allows_draw, match_duration_minutes, score_unit) VALUES
('Football',   20, 3, 1, 0, TRUE,  120, 'goals'),    -- 1
('Cricket',    15, 2, 1, 0, TRUE,  210, 'runs'),     -- 2
('Basketball', 12, 2, 0, 0, FALSE, 120, 'points'),   -- 3
('Tennis',      6, 2, 0, 0, FALSE, 180, 'rubbers');  -- 4

INSERT INTO venue (name, city, capacity, courts) VALUES
('National Stadium',      'Karachi', 34000, 1),      -- 1
('KMC Football Stadium',  'Karachi', 10000, 1),      -- 2
('IBA Sports Complex',    'Karachi',  2500, 2),      -- 3
('Karsaz Indoor Arena',   'Karachi',  1500, 2),      -- 4
('IBA Tennis Courts',     'Karachi',   300, 4);      -- 5

-- ... football / cricket / basketball teams 1-10 and their players as in Milestone 1, but 6-8 players each ...

INSERT INTO team (sport_id, name, city, manager_name, manager_email) VALUES
(4, 'IBA Tennis Club', 'Karachi', 'Coach Name',  'tennis@ibaclub.pk'),     -- 11
(4, 'NED Smashers',    'Karachi', 'Manager Two', 'manager@nedsmash.pk'),   -- 12
(4, 'Habib Aces',      'Karachi', 'Manager Three','manager@habibaces.pk'), -- 13
(4, 'FAST Volleys',    'Karachi', 'Manager Four', 'manager@fastvolley.pk');-- 14

-- players for teams 11-14 (team 11 gets 5 of its 6 allowed players)

INSERT INTO tournament (sport_id, name, start_date, end_date) VALUES
(4, 'Karachi Inter-University Tennis Championship', CURRENT_DATE - 10, CURRENT_DATE + 10);  -- e.g. 4

CALL sp_register_team(4, 11);
CALL sp_register_team(4, 12);
CALL sp_register_team(4, 13);
CALL sp_register_team(4, 14);

-- same time, different courts: allowed. Same court would be rejected.
CALL sp_schedule_match(4, 5, 11, 12, (CURRENT_DATE - 7) + TIME '16:00', 1);   -- match n
CALL sp_schedule_match(4, 5, 13, 14, (CURRENT_DATE - 7) + TIME '16:00', 2);   -- match n+1
CALL sp_schedule_match(4, 5, 11, 13, (CURRENT_DATE + 3) + TIME '16:00', 1);   -- future fixture
CALL sp_schedule_match(4, 5, 12, 14, (CURRENT_DATE + 3) + TIME '16:00', 2);   -- future fixture

CALL sp_record_result(<match n>,   2, 1);   -- tournament becomes 'ongoing' here
CALL sp_record_result(<match n+1>, 0, 3);

INSERT INTO match_stat (match_id, player_id, stat_type, stat_value) VALUES
(<match n>, <IBA player>, 'aces', 7),
(<match n>, <IBA player>, 'rubbers_won', 1);
```

### Step 5: Prove every rule (`sql/tests.sql`)

Each test is wrapped so that a rejection prints `PASS` and the script carries on. The whole file runs inside a transaction that is **rolled back**, so the sample data is left untouched. Paste the output into report §5 as evidence.

```sql
BEGIN;

-- Pattern for "this must be REJECTED"
DO $$
BEGIN
    CALL sp_record_result(<a scheduled tennis match id>, 1, 1);
    RAISE NOTICE 'FAIL: tennis draw was accepted';
EXCEPTION WHEN others THEN
    RAISE NOTICE 'PASS (draw rejected): %', SQLERRM;
END $$;

-- Pattern for "this must SUCCEED": just run it, then SELECT to show the effect
CALL sp_record_result(<a scheduled football match id>, 1, 1);
SELECT team, played, won, drawn, lost, points FROM v_points_table WHERE tournament_id = <id>;

ROLLBACK;
```

Tests to include (owner in brackets):

| # | Rule | Rejected case | Accepted case |
|---|---|---|---|
| T1 | Roster limit [B] | 7th player into the tennis team | 6th player |
| T2 | Unique jersey [A] | Duplicate jersey in the same team | Same jersey in another team |
| T3 | Same-sport registration [C] | Football team into the tennis tournament | Tennis team into the tennis tournament |
| T4 | Registration window [C] | Register into an ongoing tournament | Register into the upcoming one, **even after a fixture is scheduled** (proves B1) |
| T5 | Withdraw [C] | Withdraw a team that has fixtures | Withdraw a team that has none |
| T6 | Registered teams only [B] | Fixture with an unregistered team | Both teams registered |
| T7 | Court clash [B] | Same venue, same court, overlapping time | Same time on **another court** |
| T8 | Team clash [B] | Team double-booked | Same teams the next day |
| T9 | Tournament dates [B] | Fixture after `end_date` | Inside the dates |
| T10 | No draws [C] | Tennis or basketball draw | Football draw |
| T11 | Standings [B] | n/a | Record a result, then show `v_points_table` changed correctly (check it by hand) |
| T12 | Completed is final [B] | UPDATE or DELETE a completed match | DELETE a *scheduled* match (proves `RETURN OLD`, B2) |
| T13 | Insert as completed [B] | INSERT a match with status `completed` | n/a |
| T14 | Stats [B] | Stat for a player not in the match, a stat on a scheduled match, an unknown `stat_type` | A valid stat on a completed match |
| T15 | Complete a tournament [C] | Complete while fixtures are still scheduled | Complete after the last result |
| T16 | FK RESTRICT [A] | Delete a venue that has matches | Delete an unused venue |

### Step 6: Diagrams

- [ ] **ERD (Crow's Foot).** Update the Milestone 1 diagram:
  - parent ends become `||` (mandatory one)
  - add the new columns
  - update the legend
- [ ] **Relational schema.** Rebuild the database, then use pgAdmin → right-click `tournament_db` → **ERD For Database** and export it as an image. That satisfies "DB Designer or similar tool".

### Step 7: Business rules, with where each one is enforced (report §3)

This table is the strongest single argument for the database grade. Each rule maps to the exact object that enforces it.

| # | Rule | Enforced by |
|---|---|---|
| R1 | A team plays exactly one sport; team names are unique within a sport | FK `team.sport_id`, `UNIQUE(sport_id, name)` |
| R2 | A squad can't exceed the sport's `max_roster` | `trg_roster_limit` (row lock against races) |
| R3 | Jersey numbers are 0–99 and unique within a team | `CHECK`, `UNIQUE(team_id, jersey_no)` |
| R4 | A team registers only for a tournament of its own sport, and only while it is upcoming | `sp_register_team` |
| R5 | A team withdraws only before the start, and only with no active fixtures | `sp_withdraw_team` |
| R6 | A match is between two different teams, both registered | `CHECK(home <> away)`, `trg_validate_match` |
| R7 | A match falls within the tournament dates | `trg_validate_match` |
| R8 | A court never hosts two overlapping matches, and a team never plays two at once (length is per sport) | `trg_validate_match` |
| R9 | No draw in sports that don't allow one (tennis, basketball) | `sp_record_result` |
| R10 | Recording a result updates both teams' standings automatically | `trg_update_standings` |
| R11 | A completed match is final: it can't be edited or deleted | `trg_a_lock_completed_match` |
| R12 | Stats are recorded only for completed matches, only for players in them, and only of known types | `trg_validate_match_stat`, `CHECK` |
| R13 | Lifecycle: upcoming → ongoing (first result) → completed (no fixtures left) / cancelled | `CHECK(status)`, procedures |
| R14 | Venues, teams or players with history can't be deleted | FK `ON DELETE RESTRICT` |
| R… | *Rules from the interview: TO FILL from the transcript (Step 8)* | |

**Use cases per role:**
- **Admin:**
  - manage venues and courts
  - create, cancel and complete tournaments
  - schedule, reschedule and cancel fixtures
  - record results and player stats
  - manage any team
- **Team manager:**
  - edit their own team
  - manage the roster
  - register or withdraw their team
  - view fixtures, standings and leaderboards
- **Both roles:** points table, upcoming fixtures, top performers.

### Step 8: Interview → design (report §2). TO FILL from the transcript

The interviewee is a **tennis coach** at IBA (`intervieweedetails.md`). Once the transcript is in `docs/`, fill in this table with one row per point the coach made that changes the system. The first rows are design decisions that are **already in the schema**; confirm each one against the transcript, or reword it.

| What the coach said (with timestamp) | Design decision | Where in the database |
|---|---|---|
| *TO CONFIRM:* inter-university/club tennis is played as team ties (singles + doubles) | Tennis modelled as team ties; score = rubbers won | `sport` row `Tennis`, `score_unit = 'rubbers'` |
| *TO CONFIRM:* one venue runs several courts at once | Courts per venue; clashes checked per court | `venue.courts`, `match.court_no`, `trg_validate_match` |
| *TO CONFIRM:* tennis matches can't end level | No draws | `sport.allows_draw`, `sp_record_result` |
| *TO CONFIRM:* match length varies by sport/format | Duration per sport | `sport.match_duration_minutes` |
| *TO FILL* | | |
| *TO FILL* | | |

If the coach raises something else (age or gender categories, seeding, court booking, umpires), add it only as a column or CHECK, so the design stays at 8 tables.

**Proof of interview must be a video.** Record a short video follow-up, or record the optional second interview (§8) on video, and ask the instructor whether the current audio is acceptable.

---

## 4. Screens and their SQL (report §7)

The app uses only **parameterized queries** (`$1, $2, …`), never string concatenation. That prevents SQL injection; say so in the report. For each screen, the report needs four things: purpose and actions, how users navigate to and from it, the SQL, and the CRUD operations.

### S1: Role select (start screen) [C]
- **Purpose:** choose Admin, or Team manager plus their team. No passwords and no user table, so the design stays at 8 tables. Report this as a limitation.
- **Navigation:** goes to S2.
- **CRUD:** R.

```sql
SELECT t.team_id, t.name, s.name AS sport, t.manager_name
FROM team t JOIN sport s ON s.sport_id = t.sport_id
ORDER BY s.name, t.name;
```

### S2: Dashboard [C]
- **Purpose:** upcoming fixtures and recent results.
- **Navigation:** from S1. Links to S6 and S9, and to S7 for the admin.
- **CRUD:** R.

```sql
SELECT * FROM v_upcoming_fixtures ORDER BY match_datetime LIMIT 5;

SELECT m.match_id, t.name AS tournament, h.name AS home_team, m.home_score,
       m.away_score, a.name AS away_team, s.score_unit, m.match_datetime
FROM match m
JOIN tournament t ON t.tournament_id = m.tournament_id
JOIN sport s      ON s.sport_id = t.sport_id
JOIN team h       ON h.team_id = m.home_team_id
JOIN team a       ON a.team_id = m.away_team_id
WHERE m.status = 'completed'
ORDER BY m.match_datetime DESC
LIMIT 5;
```

### S3: Venues (admin) [A]
- **Purpose:** manage venues and their courts.
- **Navigation:** from the admin menu.
- **CRUD:** C R U D.

```sql
SELECT venue_id, name, city, capacity, courts FROM venue ORDER BY city, name;
INSERT INTO venue (name, city, capacity, courts) VALUES ($1, $2, $3, $4) RETURNING venue_id;
UPDATE venue SET name = $2, city = $3, capacity = $4, courts = $5 WHERE venue_id = $1;
DELETE FROM venue WHERE venue_id = $1;   -- rejected by FK RESTRICT if any match uses it: show the error
```

### S4: Teams [A]
- **Purpose:** list, create, edit and delete teams. A manager edits only their own team.
- **Navigation:** goes to S5 for a team's roster.
- **CRUD:** C R U D.

```sql
SELECT t.team_id, t.name, t.city, s.name AS sport, t.manager_name, t.manager_email,
       (SELECT COUNT(*) FROM player p WHERE p.team_id = t.team_id) AS players, s.max_roster
FROM team t JOIN sport s ON s.sport_id = t.sport_id
ORDER BY s.name, t.name;

INSERT INTO team (sport_id, name, city, manager_name, manager_email)
VALUES ($1, $2, $3, $4, $5) RETURNING team_id;

-- sport_id is deliberately NOT updatable (B15)
UPDATE team SET name = $2, city = $3, manager_name = $4, manager_email = $5 WHERE team_id = $1;

DELETE FROM team WHERE team_id = $1;     -- rejected (FK RESTRICT) once the team has matches
```

### S5: Roster [A]
- **Purpose:** add, edit and remove players.
- **Navigation:** from S4.
- **CRUD:** C R U D.
- **Demo moment:** the roster-full trigger rejecting a player.

```sql
SELECT player_id, jersey_no, name, position, dob, date_part('year', age(dob))::int AS age
FROM player WHERE team_id = $1 ORDER BY jersey_no;

INSERT INTO player (team_id, name, dob, position, jersey_no)
VALUES ($1, $2, $3, $4, $5) RETURNING player_id;          -- trg_roster_limit, UNIQUE(team_id, jersey_no)

UPDATE player SET name = $2, dob = $3, position = $4, jersey_no = $5 WHERE player_id = $1;

DELETE FROM player WHERE player_id = $1;                  -- rejected if the player has stats (B14)
```

### S6: Tournaments and tournament detail [C]
- **Purpose:** create, edit, cancel and complete tournaments; register or withdraw teams; view the points table.
- **Navigation:** from S2. Goes to S7 and S9.
- **CRUD:** C R U D.

```sql
-- list (grouping by the PK lets us select the other tournament columns)
SELECT t.tournament_id, t.name, s.name AS sport, t.start_date, t.end_date, t.status,
       COUNT(tt.team_id) AS teams
FROM tournament t
JOIN sport s ON s.sport_id = t.sport_id
LEFT JOIN tournament_team tt ON tt.tournament_id = t.tournament_id
GROUP BY t.tournament_id, s.name
ORDER BY t.start_date DESC;

INSERT INTO tournament (sport_id, name, start_date, end_date) VALUES ($1, $2, $3, $4) RETURNING tournament_id;
UPDATE tournament SET name = $2, start_date = $3, end_date = $4 WHERE tournament_id = $1 AND status = 'upcoming';
UPDATE tournament SET status = 'cancelled' WHERE tournament_id = $1 AND status IN ('upcoming', 'ongoing');
CALL sp_complete_tournament($1);
DELETE FROM tournament WHERE tournament_id = $1;   -- blocked once it has completed matches (B2): cancel instead

-- detail: points table
SELECT position, team_id, team, played, won, drawn, lost, points
FROM v_points_table WHERE tournament_id = $1 ORDER BY position, team;

-- detail: teams that could still register (same sport, not yet registered)
SELECT tm.team_id, tm.name
FROM team tm JOIN tournament t ON t.sport_id = tm.sport_id
WHERE t.tournament_id = $1
  AND NOT EXISTS (SELECT 1 FROM tournament_team tt
                  WHERE tt.tournament_id = $1 AND tt.team_id = tm.team_id)
ORDER BY tm.name;

CALL sp_register_team($1, $2);
CALL sp_withdraw_team($1, $2);
```

### S7: Fixtures (admin) [B]
- **Purpose:** schedule, reschedule or cancel matches for a tournament.
- **Navigation:** from S6. Goes to S8 for a match.
- **CRUD:** C R U.
- **Demo moment:** a court clash being rejected.

```sql
SELECT m.match_id, m.match_datetime, h.name AS home_team, a.name AS away_team,
       v.name AS venue, m.court_no, m.status, m.home_score, m.away_score
FROM match m
JOIN team h  ON h.team_id = m.home_team_id
JOIN team a  ON a.team_id = m.away_team_id
JOIN venue v ON v.venue_id = m.venue_id
WHERE m.tournament_id = $1
ORDER BY m.match_datetime;

-- dropdowns
SELECT tm.team_id, tm.name FROM tournament_team tt JOIN team tm ON tm.team_id = tt.team_id
WHERE tt.tournament_id = $1 ORDER BY tm.name;
SELECT venue_id, name, courts FROM venue ORDER BY name;

CALL sp_schedule_match($1, $2, $3, $4, $5, $6);    -- tournament, venue, home, away, datetime, court
UPDATE match SET match_datetime = $2, venue_id = $3, court_no = $4 WHERE match_id = $1;   -- re-validated by trigger
UPDATE match SET status = 'cancelled' WHERE match_id = $1;                                 -- blocked if completed
```

Optional showcase query for "Which courts are free at this time?" (`$1` venue, `$2` start time, `$3` duration in minutes):

```sql
SELECT c.court_no
FROM venue v
CROSS JOIN LATERAL generate_series(1, v.courts) AS c(court_no)
WHERE v.venue_id = $1
  AND NOT EXISTS (
      SELECT 1
      FROM match m
      JOIN tournament t ON t.tournament_id = m.tournament_id
      JOIN sport s      ON s.sport_id = t.sport_id
      WHERE m.venue_id = v.venue_id AND m.court_no = c.court_no AND m.status <> 'cancelled'
        AND m.match_datetime < $2::timestamp + make_interval(mins => $3)
        AND $2::timestamp < m.match_datetime + make_interval(mins => s.match_duration_minutes));
```

### S8: Record result and stats (admin) [B]
- **Purpose:** enter the final score and per-player stats.
- **Navigation:** from S7. Goes back to S6, where the standings are now updated.
- **CRUD:** U (match), C U D (`match_stat`).

```sql
-- players of both teams, for the stats form
SELECT p.player_id, p.name, p.jersey_no, tm.name AS team
FROM match m
JOIN player p ON p.team_id IN (m.home_team_id, m.away_team_id)
JOIN team tm  ON tm.team_id = p.team_id
WHERE m.match_id = $1
ORDER BY tm.name, p.jersey_no;

-- saved as ONE transaction: the result and its stats are stored together or not at all
BEGIN;
CALL sp_record_result($1, $2, $3);                -- fires trg_update_standings
INSERT INTO match_stat (match_id, player_id, stat_type, stat_value) VALUES ($1, $4, $5, $6);  -- once per stat row
COMMIT;                                           -- any trigger error leads to ROLLBACK

UPDATE match_stat SET stat_value = $4 WHERE match_id = $1 AND player_id = $2 AND stat_type = $3;
DELETE FROM match_stat WHERE match_id = $1 AND player_id = $2 AND stat_type = $3;
```

### S9: Leaderboards [C]
- **Purpose:** top performers per tournament and stat.
- **Navigation:** from S2 and S6.
- **CRUD:** R.

```sql
SELECT DISTINCT stat_type FROM v_top_performers WHERE tournament_id = $1 ORDER BY stat_type;

SELECT RANK() OVER (ORDER BY total DESC) AS rank, player, team, total
FROM v_top_performers
WHERE tournament_id = $1 AND stat_type = $2
ORDER BY total DESC
LIMIT 10;
```

**CRUD coverage:** C, R, U and D are all demonstrated on `venue`, `team`, `player`, `tournament` and `match_stat`. `tournament_team` gets C and D through procedures, and `match` gets C and U.

---

## 5. Minimal app (keep it thin: presentable and working is enough)

**Stack** (as stated in Milestone 1): React (Vite) → Express → `pg` (node-postgres) → PostgreSQL 18. Node 22 is installed.

```bash
mkdir server && cd server && npm init -y && npm i express pg cors dotenv
cd .. && npm create vite@latest client -- --template react && cd client && npm i && npm i react-router-dom
```

`server/.env` (never commit it; commit a `.env.example` without the password):
```
PGHOST=localhost
PGPORT=5432
PGDATABASE=tournament_db
PGUSER=postgres
PGPASSWORD=your_password
```

`server/db.js`:
```js
require('dotenv').config();
const { Pool } = require('pg');
module.exports = new Pool();   // reads the PG* variables above
```

Route pattern: one per action. Database errors raised by triggers and procedures are sent back to the UI unchanged, which is how the business rules become visible.

```js
app.post('/api/tournaments/:id/register', async (req, res, next) => {
  try {
    await pool.query('CALL sp_register_team($1, $2)', [req.params.id, req.body.teamId]);
    res.status(201).json({ ok: true });
  } catch (err) { next(err); }
});

app.use((err, req, res, next) => res.status(400).json({ error: err.message }));  // e.g. "Roster full: ..."
```

Use a transaction for S8:

```js
const client = await pool.connect();
try {
  await client.query('BEGIN');
  await client.query('CALL sp_record_result($1, $2, $3)', [matchId, homeScore, awayScore]);
  for (const s of stats) {
    await client.query(
      'INSERT INTO match_stat (match_id, player_id, stat_type, stat_value) VALUES ($1, $2, $3, $4)',
      [matchId, s.playerId, s.statType, s.value]);
  }
  await client.query('COMMIT');
} catch (e) {
  await client.query('ROLLBACK');
  throw e;
} finally {
  client.release();
}
```

**For a presentable look with no CSS work**, add Pico.css, a classless stylesheet, to `client/index.html`: `<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/@picocss/pico@2/css/pico.min.css">`. Plain `<table>`, `<form>` and `<button>` elements then look clean. On every form, show `error` from the API in a red box.

**Connectivity, for report §6:** the browser runs React, which calls the Express API over HTTP/JSON. Express holds a `pg` connection pool to PostgreSQL on port 5432, with credentials from `.env`. Every query is parameterized. Procedures are run with `CALL`. Multi-step writes use `BEGIN`/`COMMIT`/`ROLLBACK` on one pooled connection. Errors from `RAISE EXCEPTION` come back as the API's error message.

---

## 6. Final report checklist (official format, in order)

| § | Section | What goes in | Source | Owner |
|---|---|---|---|---|
| 1 | Title page | Course, project title, names, ERPs | Milestone 1 | C |
| 2 | Business scenario and research | Domain, problem, purpose, significance; **interview summary + Interview → design table** (§3 Step 8); **comparison of ≥2 existing apps** (features / strengths / limitations), e.g. CricHeroes, Challonge, TournamentSoftware.com | New | C |
| 3 | Business rules and use cases | Rules table (§3 Step 7) and use cases per role | Milestone 1 §7, expanded | C |
| 4 | Data modeling | Entities and attributes, relationships, cardinality and participation, **ERD (Crow's Foot)** | Milestone 1 §2–4 plus fixes | A |
| 5 | Database design and implementation | Relational schema diagram; **FDs and 1NF/2NF/3NF argument**; DDL snippets with PK, FK, UNIQUE and CHECK explained; **every trigger, procedure and view, with its purpose**; sample data; `tests.sql` output as evidence | Milestone 1 plus review | A (tables), B (triggers), C (procedures, views) |
| 6 | Application design and flow | Framework and connectivity (§5); wireframes (paper or Excalidraw is fine); **flow diagram** of the main journeys (admin: tournament → register → schedule → result → standings; manager: role select → roster → register → view) | New | B, C |
| 7 | Screen by screen | For S1–S9: purpose and actions, navigation, SQL, CRUD (§4), plus a screenshot | §4 | Each screen's owner |
| 8 | Team contributions | Who built which tables, triggers, procedures, views and screens | §1 | All |

---

## 7. Demo video and submission

**Demo video (2–3 min), one continuous user journey:**
1. Role select, then the dashboard.
2. Admin creates a tennis tournament.
3. Manager adds a player, and **the roster-full trigger rejects the next one**; then registers the team.
4. Admin schedules two matches at the same time on two courts, and **a third on a busy court is rejected**.
5. Admin records a result with stats, and **a tennis draw is rejected**.
6. The points table and leaderboards update.

**Submission checklist:**
- [ ] 1. SQL script(s): `sql/sports_management.sql` (and `sample_data.sql`). Tested on a fresh database with `ON_ERROR_STOP=1`.
- [ ] 2. Proof of interview: **video**.
- [ ] 3. Code ZIP: `sql/`, `server/`, `client/`, `README.md` and `.env.example`, with **no `node_modules` and no `.env`**. Unzip it into an empty folder and follow the README to confirm it runs.
- [ ] 4. Report PDF (§6 checklist).
- [ ] 5. Demo video, 2–3 min.

**README run steps:** (1) create `tournament_db` and run both SQL files (§3 Step 1); (2) in `server`, run `npm install`, copy `.env.example` to `.env`, set the password, then `node index.js`; (3) in `client`, run `npm install` then `npm run dev`.

---

## 8. Presentation prep and optional second interview

**Likely questions. Each member answers for their own objects.**
- Why is the design in 3NF, and why keep `points` (and `played`) as redundant columns?
- In what order do the triggers fire, and why the `trg_a_` prefix?
- Why is the standings trigger an AFTER trigger, and why does the lock trigger `RETURN OLD` on delete?
- What happens if two managers add the last roster spot at the same moment? (`FOR UPDATE` row lock.)
- How does a click in React reach PostgreSQL? Show the parameterized query.
- Which screen does C, R, U and D on which table?
- How did the interview change the design? (Tennis, courts, no draws, match duration.)

**Optional second interview (record it on VIDEO to satisfy submission item 2).** Questions:
1. How do teams or players register for tournaments today: forms, WhatsApp, Excel?
2. How is a tennis tie structured (singles and doubles rubbers, best of 3 sets)?
3. How are courts and times allocated, and what happens when matches overrun or are delayed?
4. Who records results, who verifies them, and are results ever corrected afterwards?
5. What eligibility rules apply (age category, gender, university enrolment)?
6. How are standings, seedings and tie-breaks decided?
7. Which tools do you use now, and what is most frustrating about them?
8. If an app did one thing for you, what should it be?
