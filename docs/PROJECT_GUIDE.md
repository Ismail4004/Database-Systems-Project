# Project Reference Guide: Multi-Sport Tournament Management System

CS 341 Database Systems, Fall 2026. **Final submission: 10 Dec 2026 (no extensions).**

This guide covers everything from the reviewed Milestone 1 to submission. **The database is what gets graded**, so most of this guide is about the database. The app only has to be **presentable and working**; keep it minimal.

Read [`MILESTONE1_REVIEW.md`](MILESTONE1_REVIEW.md) first. This guide refers to its findings by number (B1, C2, …) and to its sections ("review §6"). The interview is in [`interview_transcript.md`](interview_transcript.md); its answers are cited as **Q1–Q20**.

**What the system must do** is specified in [`SRS.md`](SRS.md): requirements FR-01 to FR-40 and NFR-01 to NFR-08, each with an owner, a test and a done box. Use it to track progress. This guide explains *how* to build each one.

---

## 0. Suggested order

1. **Database** (§3): fix the schema, add the tennis changes from the interview, write the sample data and tests. **Freeze the schema before anyone builds screens.**
2. **Screens and their SQL** (§4): the queries are already written; each member wires up their own screens.
3. **Minimal app** (§5), in parallel with the report research.
4. **Report** (§6), in the official order.
5. **Demo video and packaging** (§7).

## 1. Who does what

Every member owns part of the **database**, because that's what's graded and there are marks for individual contribution. Each member also owns the screens that use their objects, and writes the report text for both.

| Member | Database ownership | Screens (§4) | Other |
|---|---|---|---|
| **A** (Omer Qazi) | Tables and constraints, all new columns (review §6.2), sample data, FDs and normalization, ERD fixes | S3 Venues, S4 Entries, S5 Roster | Report §4–5 (data model, schema) |
| **B** (Junaid Ahmed) | The 5 triggers, `sp_seed_entries`, `sp_make_knockout_draw`, and their tests | S7 Fixtures and draw, S8 Record result | App skeleton (§5), demo video |
| **C** (Muhammad Ismail) | `sp_register_team`, `sp_withdraw_team`, `sp_schedule_match`, `sp_record_result`, `sp_complete_tournament`, the 3 views, and their tests | S1 Role select, S2 Dashboard, S6 Tournaments, S9 Leaderboards | Interview summary, app comparison, business rules, use cases, report assembly |

**Commit under your own name**, so the history shows who did what.

## 2. Repo layout

```
Database-Systems-Project/
├── sql/
│   ├── 01_schema.sql              # A: tables, constraints, indexes
│   ├── 02_triggers_and_draw.sql   # B: 5 triggers, sp_seed_entries, sp_make_knockout_draw
│   ├── 03_procedures.sql          # C: the other 5 procedures
│   ├── 04_views.sql               # C: the 3 views
│   ├── 05_sample_data.sql         # A: simulated data, loaded through the procedures
│   ├── 06_tests.sql               # everyone, one section each: pass + rejected case per rule
│   └── build.sql                  # runs 01-06 in order on a fresh tournament_db
├── setup.bat / setup.sh           # one-click rebuild + tests (see README)
├── server/                        # Express + pg (thin)
├── client/                        # React + Vite (thin)
├── docs/                          # this guide, the SRS, the review, the interview transcript
├── report/                        # diagrams, screenshots, report source
├── README.md                      # how to run (needed for the code ZIP)
└── .gitignore                     # node_modules/, .env
```

One file per owner means nobody edits the same file at the same time, so there are no merge conflicts. For the submission, the files can be concatenated into one `sports_management.sql` in the order above.

---

## 3. Database (graded core)

### Step 1: Local database setup

PostgreSQL 18 and pgAdmin 4 are installed at `C:\Program Files\PostgreSQL\18`. **Rebuild from scratch every time anything in `sql/` changes; never patch a live database by hand.** One command does it all:

- Windows: double-click `setup.bat`
- Git Bash / macOS / Linux: `./setup.sh`

It drops and recreates `tournament_db`, then runs `01`–`04`, the sample data and the tests (see `sql/build.sql`). `ON_ERROR_STOP` makes it stop at the first error instead of carrying on with half a schema. Until `02`–`04` contain the procedures, it builds the tables and skips the sample data and tests.

### Step 2: Apply the review fixes (A: `01_schema.sql` ✅; B: `02_triggers_and_draw.sql` ✅; C: `03_procedures.sql`, `04_views.sql` ✅)

Start from the Milestone 1 DDL (report Appendix A). Every snippet is in the review.

**Tables (review §6.2, plus B11 and B14):**
- [x] `sport`: `allows_draw`, `match_duration_minutes`, `score_unit` (now including `'sets'`)
- [x] `venue`: `courts`, `surface`
- [x] `player`: `ranking`; make `jersey_no` nullable
- [x] `tournament`: `format`, `sponsorship_budget`, `prize_money`, `CHECK (prize_money <= sponsorship_budget)`
- [x] `tournament_team`: `seed` and `UNIQUE (tournament_id, seed)`; `score_for`/`score_against` left out (optional, OI-4; add them only if B does the tie-breaker)
- [x] `match`: `court_no`, `round_no`, `umpire_name`; extend the completed-match CHECK to require `umpire_name`
- [x] `match_stat`: CHECK list on `stat_type`; `player_id` becomes `ON DELETE RESTRICT`
- [x] A4: `played` is **kept** as a documented, trigger-maintained derived column, protected by `CHECK (played = won + drawn + lost)` (SRS OI-3 closed).
- [x] Extra constraints added: `points_win >= points_draw >= points_loss`; a match that isn't completed has no score.

**Triggers:**
- [x] `fn_check_roster_limit` and `trg_roster_limit` (review §5.6)
- [x] `fn_validate_match` and `trg_validate_match`: the final version in review §5.3, which includes the court, date, rest-period, round-robin and knockout rules
- [x] `fn_lock_completed_match` and its trigger: `BEFORE UPDATE OR DELETE`, with `RETURN OLD` (review §5.1)
- [x] `trg_update_standings` becomes an AFTER trigger (review §5.2)
- [x] `fn_validate_match_stat` gets the completed-match check (review §5.8)

**Procedures:**
- [x] `sp_schedule_match`: adds `p_court_no` and `p_round_no`, and no longer changes status (review §5.4)
- [x] `sp_record_result`: adds `p_umpire`, needs a winner where required, and flips the tournament to ongoing (review §5.5)
- [x] New: `sp_complete_tournament` (review §5.7), `sp_withdraw_team` (review §5.10) (C); `sp_seed_entries` and `sp_make_knockout_draw` (review §6.3) (B)
- [x] Add every new procedure to the `DROP PROCEDURE` line at the top (in `01_schema.sql`)

**Views and indexes:**
- [x] `v_upcoming_fixtures` (review §5.9)
- [x] Swap `idx_match_venue_court_time` in for the old venue/time index, and add `idx_match_home_team` and `idx_match_away_team`

**Finally:**
- [x] Rebuild (Step 1). The script must run top to bottom with no errors.

### Step 3: Normalization write-up

Copy the FD table from review §4 into report §5, along with its 1NF, 2NF and 3NF/BCNF argument. Add two short paragraphs:
1. **Intentional redundancy.** `points` (and `played`, if kept) can be derived from `match` and `sport`. They are kept as trigger-maintained summaries for fast reads, and are protected by `CHECK (played = won + drawn + lost)` and by `trg_update_standings`.
2. **Why set scores are not stored as text.** "6-4 3-6 7-5" in one column would break 1NF (Q15), so the score is the number of sets or rubbers won.

### Step 4: Simulated sample data (`sql/05_sample_data.sql`)

The data is invented. What matters is that it's **consistent** and **always looks current**.

**Rules for the data:**
1. **Dates relative to `CURRENT_DATE`**, so the data looks right whenever the presentation happens. For example, `(CURRENT_DATE - 3) + TIME '10:00'` is three days ago.
2. **Scores that match `score_unit`.** Football 2–1 (goals), cricket 165–142 (runs), basketball 78–71 (points), tennis singles and doubles 2–1 (sets), tennis team 2–1 (rubbers). A side's player stats never add up to more than its score.
3. **Load through the procedures** (`sp_register_team`, `sp_make_knockout_draw`, `sp_schedule_match`, `sp_record_result`, `sp_complete_tournament`), never with raw INSERTs into `tournament_team` or `match`. That way the sample data itself proves the triggers work.
4. **Insert every tournament as `upcoming`** (the default) and let the procedures move it along.
5. **Cover every state and format:**
   - one completed tournament
   - an ongoing **knockout** with past results and future rounds
   - an ongoing **round robin**
   - an upcoming tournament that has entries but no results yet
6. **Fixed IDs.** IDs are predictable because the database is rebuilt from scratch every time, so keep the insert order fixed and write each ID in a comment. **Subqueries are not allowed inside `CALL` arguments**, so use literal IDs.
7. **Every result names an umpire** (Q15). Use invented names.

**The file: `sql/05_sample_data.sql`** (done, owner A). It follows every rule above. It has been checked against the reference SQL in the review: everything loads through the procedures with no errors, and checks T25a–e pass.

| ID range | What |
|---|---|
| sport 1–6 | Football, Cricket, Basketball, Tennis Singles (1 player), Tennis Doubles (2), Tennis Team (6) |
| venue 1–6 | National Stadium, KMC, IBA Sports Complex (2 courts), Karsaz (2), **IBA Tennis Courts (4, synthetic)**, **City Clay Courts (3, clay)** |
| team 1–10 | football 1–4, cricket 5–7, basketball 8–10 (6–7 players each) |
| team 11–18 | men's singles entries (ranked, one unranked) |
| team 19–21 | doubles pairs, exactly 2 players each (Q12) |
| team 22–25 | university squads; **25 FAST Karachi has 5 of 6** (demo: add a 6th, then the 7th is rejected) |
| team 26–29 | women's singles entries |

| Tournament | Format | State on any day you load it | Matches |
|---|---|---|---|
| 1 Football league | round robin | ongoing, 4 of 6 played | 1–4 done, 5–6 upcoming |
| 2 Sindh T20 Cup | round robin | **completed** | 7–9 |
| 3 Basketball cup | round robin | ongoing | 10 done, 11–12 upcoming |
| 4 IBA Open Men's Singles | **knockout** | ongoing | QF 13–16 (made by `sp_make_knockout_draw`), SF 17–18 done, **final 19 upcoming** (seed 1 v 2) |
| 5 Doubles | round robin (3 pairs, Q9) | ongoing | 20–21 done, 22 upcoming |
| 6 Team championship | round robin, scores in rubbers | ongoing | 23–26 done, 27–28 upcoming |
| 7 IBA Open Women's Singles | knockout | **upcoming**, 4 entries, no draw | none: run the draw live in the demo |

Live demo commands this data supports:
- `CALL sp_make_knockout_draw(7, 6, (CURRENT_DATE + 4) + TIME '10:00');` makes the women's semi-finals.
- `CALL sp_record_result(19, 2, 1, 'Saima Akhtar');` plays the men's final, then `CALL sp_complete_tournament(4);`
- `INSERT INTO player (team_id, name, dob, position) VALUES (25, 'New Player', '2003-01-01', 'Singles');` works once, then is rejected.

### Step 5: Prove every rule (`sql/06_tests.sql`)

`sql/06_tests.sql` already has the harness and section A's tests. Add yours to your own section with the two helpers. Each helper undoes its statement afterwards, and the whole file is **rolled back** at the end. It finishes with a PASS/FAIL table and the totals: paste those into report §5 as evidence.

```sql
-- must be REJECTED with exactly this SQLSTATE (P0001 = RAISE EXCEPTION in a trigger or procedure)
CALL pg_temp.expect_error('T15a knockout final cannot end level',
     $q$ CALL sp_record_result(19, 1, 1, 'Saima Akhtar') $q$, 'P0001');
-- must SUCCEED
CALL pg_temp.expect_ok('T7b same time, another court',
     $q$ CALL sp_schedule_match(...) $q$);
```

Naming the SQLSTATE matters. A generic `WHEN others` would turn a typo or a missing procedure into a false PASS. Codes: P0001 raised by your code, 23514 CHECK, 23505 UNIQUE, 23001 FK with `ON DELETE RESTRICT`, 23503 other FKs. For a multi-step check (e.g. T17 standings), use a DO block that ends with `CALL pg_temp.ok('T17 ...', <boolean>, 'detail');`.

<details><summary>The original idea, for reference</summary>


```sql
BEGIN;

-- Pattern for "this must be REJECTED"
DO $$
BEGIN
    CALL sp_record_result(12, 1, 1, 'A. Karim');      -- a knockout tennis match ending level
    RAISE NOTICE 'FAIL: draw accepted';
EXCEPTION WHEN others THEN
    RAISE NOTICE 'PASS (draw rejected): %', SQLERRM;
END $$;

-- Pattern for "this must SUCCEED": run it, then SELECT to show the effect
CALL sp_record_result(<a scheduled football match>, 1, 1, 'Referee Name');
SELECT team, played, won, drawn, lost, points FROM v_points_table WHERE tournament_id = <id>;

ROLLBACK;
```
</details>

Tests to include (owner in brackets):

| # | Rule | Rejected case | Accepted case |
|---|---|---|---|
| T1 | Roster limit [B] ✅ | 3rd player in a doubles pair (Q12); 7th player in a tennis squad | 6th player in the squad |
| T2 | Unique jersey [A] ✅ | Duplicate jersey in the same football team | Two tennis players with no jersey number |
| T3 | Same-sport entry [C] ✅ | Doubles pair into a singles tournament | Singles entry into a singles tournament |
| T4 | Registration window [C] ✅ | Register into an ongoing tournament | Register into an upcoming one **after a fixture is scheduled** (proves B1) |
| T5 | Withdraw [C] ✅ | Withdraw an entry that has fixtures | Withdraw an entry without any |
| T6 | Registered entries only [B] ✅ | Fixture with an unregistered entry | Both entries registered |
| T7 | Court clash [B] ✅ | Same venue, same court, overlapping time | Same time on **another court** |
| T8 | One match a day (Q14) [B] ✅ | Same entry twice on one day in a tournament | The next day |
| T9 | Rest period (Q14) [B] ✅ | Same entry in another tournament, starting before match end + match length | After the rest period |
| T10 | Tournament dates [B] ✅ | Fixture after `end_date` | Inside the dates |
| T11 | Round robin (Q9) [B] ✅ | The same pair scheduled twice | A new pairing |
| T12 | Knockout (Q8) [B] ✅ | A losing entry scheduled again; an entry twice in one round | The winners in round 2 |
| T13 | Seeding (Q11) [B] ✅ | n/a | `CALL sp_seed_entries(…)`, then show the seeds follow the rankings |
| T14 | Draw (Q9, Q11) [B] ✅ | A draw with 6 entries; a second draw for the same tournament | 8 entries give 1v8, 2v7, 3v6, 4v5 on courts 1–4 |
| T15 | No draws [C] ✅ | Tennis or basketball ending level; any knockout ending level | A football round-robin draw |
| T16 | Umpire required (Q15) [C] ✅ | A result with no umpire | A result with an umpire |
| T17 | Standings [B] ✅ | n/a | Record a result, then check `v_points_table` by hand |
| T18 | Completed is final (Q16) [B] ✅ | UPDATE or DELETE a completed match | DELETE a *scheduled* match (proves `RETURN OLD`, B2) |
| T19 | Insert as completed [B] ✅ | INSERT a match with status `completed` | n/a |
| T20 | Stats [B] ✅ | Stat for a player not in the match, a stat on a scheduled match, an unknown `stat_type` | A valid stat on a completed match |
| T21 | Budget (Q4) [A] ✅ | `prize_money` above `sponsorship_budget` | Prize money within the budget |
| T22 | Complete a tournament [C] ✅ | Complete while fixtures are still scheduled | Complete after the last result |
| T23 | FK RESTRICT [A] ✅ | Delete a venue that has matches; delete a player who has stats | Delete an unused venue |
| T24 | Domain CHECKs [A] ✅ | Unknown surface, score unit, stat type or format; 0 courts; duration > 600; draw worth more than a win; bad or duplicate email; completed without umpire; score on an unplayed match; duplicate seed; played ≠ W+D+L | n/a |
| T25 | Sample data consistency [A] ✅ | n/a | Stats never exceed the score; past results and future fixtures exist; every state and format present; singles/doubles entries exactly full |

### Step 6: Diagrams

- [ ] **ERD (Crow's Foot).** Update the Milestone 1 diagram:
  - parent ends become `||`
  - add every new column
  - label TEAM as "TEAM (entry)"
  - update the legend
- [ ] **Relational schema.** Rebuild the database, then use pgAdmin → right-click `tournament_db` → **ERD For Database** and export it as an image. That satisfies "DB Designer or similar tool".

### Step 7: Business rules, with where each one is enforced (report §3)

This table is the strongest single argument for the database grade: every rule points to the exact object that enforces it. Rules that come from the interview cite their question.

| # | Rule | Source | Enforced by |
|---|---|---|---|
| R1 | An entry (team, doubles pair or singles player) belongs to one sport/discipline; names are unique within it | Q8 | FK `team.sport_id`, `UNIQUE(sport_id, name)` |
| R2 | An entry can't exceed the discipline's size: singles 1, doubles 2 (the pair chooses itself), team 6, squads as set | Q8, Q12 | `trg_roster_limit` (with a row lock against races) |
| R3 | Jersey numbers, when used, are 0–99 and unique within a team | M1 | `CHECK`, `UNIQUE(team_id, jersey_no)` |
| R4 | An entry registers only for a tournament of its own discipline, and only while it is upcoming | M1 | `sp_register_team` |
| R5 | An entry withdraws only before the start, and only with no active fixtures | — | `sp_withdraw_team` |
| R6 | A tournament is a knockout or a round robin; round robin is chosen when entries are too few for a knockout draw | Q8–Q10 | `tournament.format`, `sp_make_knockout_draw` (needs 4, 8, 16 … entries) |
| R7 | Draws follow rankings: entries are seeded by their best-ranked player, and round 1 pairs seed 1 v last, 2 v second-last, and so on | Q11, Q7 | `sp_seed_entries`, `sp_make_knockout_draw` |
| R8 | In a knockout, a loser is eliminated and each entry plays once per round | Q8 | `trg_validate_match` |
| R9 | In a round robin, each pair meets once | Q9 | `trg_validate_match` |
| R10 | A match is between two different registered entries, inside the tournament dates | M1 | `CHECK(home <> away)`, `trg_validate_match` |
| R11 | A court never hosts two overlapping matches (length is per discipline) | Q14 | `trg_validate_match`, `venue.courts`, `match.court_no` |
| R12 | An entry plays at most one match per day in a tournament, and rests at least as long as its previous match before playing elsewhere | Q14 | `trg_validate_match` |
| R13 | No draws in tennis or basketball, or in any knockout | Q8 | `sp_record_result`, `sport.allows_draw` |
| R14 | Every result is recorded with the umpire who scored it | Q15 | `CHECK` on `match`, `sp_record_result` |
| R15 | Recording a result updates both entries' standings automatically | M1 | `trg_update_standings` |
| R16 | A completed result is final: it can't be edited or deleted | Q16 | `trg_a_lock_completed_match` |
| R17 | Prize money must fit within the sponsorship budget | Q4 | `CHECK (prize_money <= sponsorship_budget)` |
| R18 | Stats are recorded only for completed matches, only for players in them, and only of known types | M1 | `trg_validate_match_stat`, `CHECK` |
| R19 | Lifecycle: upcoming → ongoing (first result) → completed (no fixtures left) / cancelled | M1 | `CHECK(status)`, the procedures |
| R20 | Venues, entries and players with history can't be deleted | — | FK `ON DELETE RESTRICT` |

**Use cases per role:**
- **Admin (organizer):**
  - manage venues, courts and surfaces
  - create tournaments (format, dates, budget, prize money); cancel or complete them
  - seed entries and make the knockout draw
  - schedule, reschedule and cancel fixtures
  - record results with the umpire and player stats
- **Entry contact (team manager, doubles partner or singles player):**
  - edit their entry and roster (including rankings)
  - register or withdraw the entry
  - view fixtures, draws, standings and leaderboards
- **Both roles:** points tables, brackets, upcoming fixtures, top performers.

### Step 8: Interview → design (report §2)

The interviewee is the **IBA tennis coach**. Confirm his name first: the transcript says "Imad", while `intervieweedetails.md` says "Eibad Sarwar". The interview lasted 7 min 38 s.

| What the coach said | Design decision | Where in the database |
|---|---|---|
| Tennis has singles, doubles and team competitions (Q8); he is taking a university team to a competition (Q2) | Three tennis disciplines; an entry is 1 player, a pair or a squad | `sport` rows Tennis Singles, Doubles and Team (`max_roster` 1, 2, 6) |
| Players choose their own doubles partners; organizers only make the draw (Q12) | A pair registers as one entry; the system makes the draw | `trg_roster_limit`, `sp_register_team`, `sp_make_knockout_draw` |
| Knockout is generally preferred; round robin is used when the entries are too few for a suitable draw, depending on the number of entries rather than the category (Q8–Q10) | Each tournament has a format; a knockout draw needs 4, 8, 16 … entries, otherwise round robin | `tournament.format`, `sp_make_knockout_draw` |
| In a knockout, players and pairs compete and the winners advance (Q8) | Losers can't be scheduled again; one match per round; no draws | `trg_validate_match`, `sp_record_result` |
| Draws are prepared according to rankings, not by the organizer's familiarity with players (Q11) | Player rankings; entries seeded by ranking; seeded first-round pairing | `player.ranking`, `tournament_team.seed`, `sp_seed_entries`, `sp_make_knockout_draw` |
| Draw-making depends on the organizer's experience (Q5); national draws are generated electronically (Q7) | The database generates the draw, so it doesn't depend on who organizes | `sp_make_knockout_draw` |
| One match per day per event; matches can be 3 or 5 sets; between events, recovery is about the length of the previous match (Q14) | One match per entry per day; rest = match duration; duration per discipline | `trg_validate_match`, `sport.match_duration_minutes` |
| Courts are synthetic, clay or grass, and the surface changes play (Q13) | Each venue records its surface | `venue.surface` |
| Court rental is a major cost (Q4) | Venues have several courts, and matches are booked per court | `venue.courts`, `match.court_no` |
| Umpires record the score on a score sheet (Q15) | Every result names its umpire; the score is stored as sets or rubbers won | `match.umpire_name` + `CHECK`, `sp_record_result`, `sport.score_unit` |
| Score disputes are rare (Q16) | A completed result is final | `trg_a_lock_completed_match` |
| Organizing starts with a fixed sponsorship budget that covers every expense, including prize money (Q4) | Budget and prize money per tournament; prize ≤ budget | `tournament.sponsorship_budget`, `prize_money`, `CHECK` |
| About half the work is manual; local and smaller ranking tournaments are run by hand, with Excel at national level (Q6–Q7) | **Problem statement:** the system targets local and university tournaments that are still run by hand | Report §2 |
| The current system is satisfactory (Q17, Q19), but software is the direction things are moving (Q18) | **Honest framing:** the value is consistency, automatic rule-checking and less dependence on the organizer's experience, not fixing a broken process | Report §2 |

**What was left out, and why** (review §6.4): itemized expenses, point-by-point score sheets, byes, cross-event rest for the same person, surface per court, categories, live federation rankings.

**Draft paragraph for report §2** (edit freely):

> We interviewed the IBA tennis coach, a Level 2 certified coach who has represented Pakistan internationally and organizes local, national and ranking tournaments. He explained that roughly half of tournament management is still manual: local and smaller ranking events are run by hand, while national events use Excel and electronically generated draws. Tournaments include singles, doubles and team events. Knockout is the preferred format, and round robin is used when there are too few entries for a proper draw. Draws are seeded from player rankings, doubles pairs form themselves, a player normally plays one match per day per event and rests for about the length of the previous match before playing in another, and umpires record every score. These points directly shaped our design: three tennis disciplines, a format per tournament, ranking-based seeding and an automatic knockout draw, per-court scheduling with rest-period checks, and mandatory umpire names on results. The coach is satisfied with current practice but expects software to become the norm. Our system's value is therefore consistency and automatic enforcement of the rules organizers currently apply from experience.

**Proof of interview must be a video** (review A2). Record a short video follow-up with the coach, for example re-asking Q8, Q11 and Q14 on camera, and ask the instructor whether the existing audio is acceptable.

---

## 4. Screens and their SQL (report §7)

The app uses only **parameterized queries** (`$1, $2, …`), never string concatenation. That prevents SQL injection; say so in the report. For each screen, the report needs four things: purpose and actions, how users navigate to and from it, the SQL, and the CRUD operations.

### S1: Role select (start screen) [C]
- **Purpose:** choose Admin, or an entry contact plus their entry. There are no passwords and no user table, so the design stays at 8 tables; report this as a limitation.
- **Navigation:** goes to S2.
- **CRUD:** R.

```sql
SELECT t.team_id, t.name, s.name AS discipline, t.manager_name
FROM team t JOIN sport s ON s.sport_id = t.sport_id
ORDER BY s.name, t.name;
```

### S2: Dashboard [C]
- **Purpose:** upcoming fixtures and recent results.
- **Navigation:** from S1. Links to S6 and S9, and to S7 for the admin.
- **CRUD:** R.

```sql
SELECT * FROM v_upcoming_fixtures ORDER BY match_datetime LIMIT 5;

SELECT m.match_id, t.name AS tournament, h.name AS home_entry, m.home_score,
       m.away_score, a.name AS away_entry, s.score_unit, m.umpire_name, m.match_datetime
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
- **Purpose:** manage venues, their number of courts and their surface (Q13).
- **Navigation:** from the admin menu.
- **CRUD:** C R U D.

```sql
SELECT venue_id, name, city, capacity, courts, surface FROM venue ORDER BY city, name;
INSERT INTO venue (name, city, capacity, courts, surface) VALUES ($1, $2, $3, $4, $5) RETURNING venue_id;
UPDATE venue SET name = $2, city = $3, capacity = $4, courts = $5, surface = $6 WHERE venue_id = $1;
DELETE FROM venue WHERE venue_id = $1;   -- rejected by FK RESTRICT if any match uses it: show the error
```

### S4: Entries (teams, pairs, singles players) [A]
- **Purpose:** list, create, edit and delete entries. An entry contact edits only their own entry.
- **Navigation:** goes to S5 for the entry's players.
- **CRUD:** C R U D.

```sql
SELECT t.team_id, t.name, t.city, s.name AS discipline, t.manager_name, t.manager_email,
       (SELECT COUNT(*) FROM player p WHERE p.team_id = t.team_id) AS players, s.max_roster
FROM team t JOIN sport s ON s.sport_id = t.sport_id
ORDER BY s.name, t.name;

INSERT INTO team (sport_id, name, city, manager_name, manager_email)
VALUES ($1, $2, $3, $4, $5) RETURNING team_id;

-- sport_id is deliberately NOT updatable (B15)
UPDATE team SET name = $2, city = $3, manager_name = $4, manager_email = $5 WHERE team_id = $1;

DELETE FROM team WHERE team_id = $1;     -- rejected (FK RESTRICT) once the entry has matches
```

### S5: Roster [A]
- **Purpose:** add, edit and remove players, including their rankings (Q11).
- **Navigation:** from S4.
- **CRUD:** C R U D.
- **Demo moment:** a 3rd player added to a doubles pair is rejected.

```sql
SELECT player_id, jersey_no, name, position, ranking, dob, date_part('year', age(dob))::int AS age
FROM player WHERE team_id = $1 ORDER BY ranking NULLS LAST, name;

INSERT INTO player (team_id, name, dob, position, jersey_no, ranking)
VALUES ($1, $2, $3, $4, $5, $6) RETURNING player_id;                 -- trg_roster_limit

UPDATE player SET name = $2, dob = $3, position = $4, jersey_no = $5, ranking = $6 WHERE player_id = $1;

DELETE FROM player WHERE player_id = $1;                             -- rejected if the player has stats (B14)
```

### S6: Tournaments and tournament detail [C]
- **Purpose:** create, edit, cancel and complete tournaments (format, budget and prize money); register or withdraw entries; view the points table (round robin) or the bracket (knockout).
- **Navigation:** from S2. Goes to S7 and S9.
- **CRUD:** C R U D.

```sql
-- list (grouping by the PK lets us select the other tournament columns)
SELECT t.tournament_id, t.name, s.name AS discipline, t.format, t.start_date, t.end_date, t.status,
       t.sponsorship_budget, t.prize_money, COUNT(tt.team_id) AS entries
FROM tournament t
JOIN sport s ON s.sport_id = t.sport_id
LEFT JOIN tournament_team tt ON tt.tournament_id = t.tournament_id
GROUP BY t.tournament_id, s.name
ORDER BY t.start_date DESC;

INSERT INTO tournament (sport_id, name, start_date, end_date, format, sponsorship_budget, prize_money)
VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING tournament_id;        -- CHECK prize <= budget (Q4)

UPDATE tournament SET name = $2, start_date = $3, end_date = $4, format = $5,
                      sponsorship_budget = $6, prize_money = $7
WHERE tournament_id = $1 AND status = 'upcoming';                   -- format is changeable only before the start (Q9)

UPDATE tournament SET status = 'cancelled' WHERE tournament_id = $1 AND status IN ('upcoming', 'ongoing');
CALL sp_complete_tournament($1);
DELETE FROM tournament WHERE tournament_id = $1;   -- blocked once it has completed matches (B2): cancel instead

-- detail (round robin): points table
SELECT position, team_id, team, played, won, drawn, lost, points
FROM v_points_table WHERE tournament_id = $1 ORDER BY position, team;

-- detail (knockout): the bracket, by round, with seeds
SELECT m.round_no, m.match_id, h.name AS home_entry, th.seed AS home_seed, m.home_score,
       m.away_score, a.name AS away_entry, ta.seed AS away_seed, m.status, m.match_datetime, m.court_no
FROM match m
JOIN team h             ON h.team_id = m.home_team_id
JOIN team a             ON a.team_id = m.away_team_id
JOIN tournament_team th ON th.tournament_id = m.tournament_id AND th.team_id = m.home_team_id
JOIN tournament_team ta ON ta.tournament_id = m.tournament_id AND ta.team_id = m.away_team_id
WHERE m.tournament_id = $1 AND m.status <> 'cancelled'
ORDER BY m.round_no, m.match_id;

-- detail: entries that could still register (same discipline, not yet registered)
SELECT tm.team_id, tm.name
FROM team tm JOIN tournament t ON t.sport_id = tm.sport_id
WHERE t.tournament_id = $1
  AND NOT EXISTS (SELECT 1 FROM tournament_team tt
                  WHERE tt.tournament_id = $1 AND tt.team_id = tm.team_id)
ORDER BY tm.name;

CALL sp_register_team($1, $2);
CALL sp_withdraw_team($1, $2);
```

### S7: Fixtures and draw (admin) [B]
- **Purpose:** seed entries, make the knockout draw, and schedule, reschedule or cancel matches (including later knockout rounds).
- **Navigation:** from S6. Goes to S8 for a match.
- **CRUD:** C R U.
- **Demo moments:** making the draw live; a court clash or a second same-day match being rejected.

```sql
SELECT m.match_id, m.round_no, m.match_datetime, h.name AS home_entry, a.name AS away_entry,
       v.name AS venue, m.court_no, v.surface, m.status, m.home_score, m.away_score
FROM match m
JOIN team h  ON h.team_id = m.home_team_id
JOIN team a  ON a.team_id = m.away_team_id
JOIN venue v ON v.venue_id = m.venue_id
WHERE m.tournament_id = $1
ORDER BY m.round_no, m.match_datetime;

-- dropdowns
SELECT tm.team_id, tm.name, tt.seed FROM tournament_team tt JOIN team tm ON tm.team_id = tt.team_id
WHERE tt.tournament_id = $1 ORDER BY tt.seed NULLS LAST, tm.name;
SELECT venue_id, name, courts, surface FROM venue ORDER BY name;

CALL sp_seed_entries($1);                              -- Q11
CALL sp_make_knockout_draw($1, $2, $3);                -- tournament, venue, start time (Q7, Q11)
CALL sp_schedule_match($1, $2, $3, $4, $5, $6, $7);    -- tournament, venue, home, away, datetime, court, round
UPDATE match SET match_datetime = $2, venue_id = $3, court_no = $4 WHERE match_id = $1;   -- re-validated by trigger
UPDATE match SET status = 'cancelled' WHERE match_id = $1;                                 -- blocked if completed
```

An optional showcase query answers "Which courts are free at this time?" (`$1` venue, `$2` start time, `$3` match length in minutes):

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
- **Purpose:** enter the final score (sets, rubbers, goals …), the umpire (Q15) and per-player stats.
- **Navigation:** from S7. Goes back to S6, where the standings or bracket are now updated.
- **CRUD:** U (match), C U D (`match_stat`).

```sql
-- players of both entries, for the stats form
SELECT p.player_id, p.name, p.jersey_no, tm.name AS entry
FROM match m
JOIN player p ON p.team_id IN (m.home_team_id, m.away_team_id)
JOIN team tm  ON tm.team_id = p.team_id
WHERE m.match_id = $1
ORDER BY tm.name, p.name;

-- saved as ONE transaction: the result and its stats are stored together or not at all
BEGIN;
CALL sp_record_result($1, $2, $3, $4);           -- match, home score, away score, umpire
INSERT INTO match_stat (match_id, player_id, stat_type, stat_value) VALUES ($1, $5, $6, $7);  -- once per stat row
COMMIT;                                          -- any trigger error leads to ROLLBACK

UPDATE match_stat SET stat_value = $4 WHERE match_id = $1 AND player_id = $2 AND stat_type = $3;
DELETE FROM match_stat WHERE match_id = $1 AND player_id = $2 AND stat_type = $3;
```

### S9: Leaderboards [C]
- **Purpose:** top performers per tournament and stat (goals, runs, aces …).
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

**CRUD coverage:** C, R, U and D are all demonstrated on `venue`, `team`, `player`, `tournament` and `match_stat`. `tournament_team` gets C and D through procedures, U through seeding. `match` gets C (schedule and draw) and U (reschedule, cancel, result).

---

## 5. Minimal app (keep it thin: presentable and working is enough)

**Stack** (as stated in Milestone 1): React (Vite) → Express → `pg` (node-postgres) → PostgreSQL 18. Node 22 is installed.

> **The skeleton is done (B).** Run it with `npm install` then `npm run dev` from the repo root (see README). Already in place:
> - `server/db.js` (the pool, plus `withTransaction`)
> - the error handler in `server/index.js`
> - `GET /api/health` and `GET /api/lookups` (all dropdown data)
> - one routes file per owner
> - the client: router, the Admin / entry-contact switcher, `api.js`, `useApi`, `ErrorBox`, and a page for each of S1–S9. **All nine screens are now built** (A: S3–S5, B: S7–S8, C: S1, S2, S6, S9)
>
> The commands and snippets below are how it was built. Each owner now only fills in their own pages and routes.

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

Route pattern: one per action. Database errors raised by triggers and procedures go back to the UI unchanged, which is how the business rules become visible in the demo.

```js
app.post('/api/tournaments/:id/draw', async (req, res, next) => {
  try {
    await pool.query('CALL sp_make_knockout_draw($1, $2, $3)',
                     [req.params.id, req.body.venueId, req.body.start]);
    res.status(201).json({ ok: true });
  } catch (err) { next(err); }
});

app.use((err, req, res, next) => res.status(400).json({ error: err.message }));  // e.g. "Entry full: ..."
```

Use a transaction for S8:

```js
const client = await pool.connect();
try {
  await client.query('BEGIN');
  await client.query('CALL sp_record_result($1, $2, $3, $4)', [matchId, homeScore, awayScore, umpire]);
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
| 2 | Business scenario and research | Domain, problem and purpose (Q6–Q7), significance (Q18); **interview summary plus the Interview → design table** (§3 Step 8); **comparison of ≥2 existing apps** (features / strengths / limitations), e.g. TournamentSoftware.com (federation draws for tennis and badminton), Challonge (bracket generator), CricHeroes (cricket scoring) | Transcript + new | C |
| 3 | Business rules and use cases | Rules table R1–R20 and use cases per role (§3 Step 7) | M1 §7, expanded | C |
| 4 | Data modeling | Entities and attributes, relationships, cardinality and participation, **ERD (Crow's Foot)** | M1 §2–4 + fixes | A |
| 5 | Database design and implementation | Relational schema diagram; **FDs and 1NF/2NF/3NF argument**; DDL snippets with PK, FK, UNIQUE and CHECK explained; **every trigger, procedure and view, with its purpose and its interview source**; sample data; `06_tests.sql` output as evidence | M1 + review | A (tables), B (triggers, draw), C (procedures, views) |
| 6 | Application design and flow | Framework and connectivity (§5); wireframes (paper or Excalidraw is fine); **flow diagram** of the main journeys (admin: tournament → entries → seed and draw → results → bracket or standings; entry contact: role select → roster → register → view) | New | B, C |
| 7 | Screen by screen | For S1–S9: purpose and actions, navigation, SQL, CRUD (§4), plus a screenshot | §4 | Each screen's owner |
| 8 | Team contributions | Who built which tables, triggers, procedures, views and screens | §1 | All |

Also update the Milestone 1 **scope and assumptions**:
- knockout is now modelled
- umpires are recorded by name
- referees' payments and ticketing stay out of scope
- add the review §6.4 limitations

---

## 7. Demo video and submission

**Demo video (2–3 min), one continuous user journey:**
1. Role select, then the dashboard.
2. Admin creates the upcoming tennis singles knockout, with a budget and prize money.
3. An entry contact adds a player, and **a 3rd doubles partner is rejected**.
4. Admin presses **Make draw**: the entries are seeded from rankings and the first round appears on courts 1–4 (Q11).
5. Admin schedules an entry for a second match the same day, and **it's rejected** (Q14).
6. Admin records a result with the umpire, and **a draw is rejected** (no draws in knockout).
7. The bracket and leaderboards update.

**Submission checklist:**
- [ ] 1. SQL script(s): the `sql/` folder (or `01`–`05` concatenated into one `sports_management.sql`). Tested with `setup` on a fresh database: no errors, every test PASS.
- [ ] 2. Proof of interview: **video** (§3 Step 8).
- [ ] 3. Code ZIP: `sql/`, `server/`, `client/`, `README.md` and `.env.example`, with **no `node_modules` and no `.env`**. Unzip it into an empty folder and follow the README to confirm it runs.
- [ ] 4. Report PDF (§6 checklist).
- [ ] 5. Demo video, 2–3 min.

**README run steps:** (1) create `tournament_db` and run both SQL files (§3 Step 1); (2) in `server`, run `npm install`, copy `.env.example` to `.env`, set the password, then `node index.js`; (3) in `client`, run `npm install` then `npm run dev`.

---

## 8. Presentation prep

**Likely questions. Each member answers for their own objects.**
- Why is the design in 3NF, and why keep `points` (and `played`) as redundant columns? Why aren't set scores stored as text?
- How do singles, doubles and team events fit without new tables? (Entries of size 1, 2 and 6.)
- How does the database make a draw? Show `sp_seed_entries` and `sp_make_knockout_draw`, and explain the 4/8/16 rule (Q9).
- In what order do the triggers fire, and why the `trg_a_` prefix? Why is the standings trigger an AFTER trigger, and why does the lock trigger `RETURN OLD` on delete?
- What happens if two people add the last roster spot at the same moment? (`FOR UPDATE` row lock.)
- How does a click in React reach PostgreSQL? Show the parameterized query and the transaction in S8.
- Which screen does C, R, U and D on which table?
- How did the interview change the design? (Step 8 table.)
