# Software Requirements Specification (SRS)
## Multi-Sport Tournament Management System

| | |
|---|---|
| Course | CS 341 Database Systems, Fall 2026, IBA Karachi (Abeera Tariq / Maria Rahim) |
| Team | Muhammad Ismail (31689), Junaid Ahmed (30715), Omer Qazi (30517) |
| Version | 1.0, 7 Dec 2026 |
| Status | Baseline for the final submission (due 10 Dec 2026) |

This document states **what the system must do**. It's the shared reference for building, testing and writing the report. The *how* lives in two companion documents:
- [`MILESTONE1_REVIEW.md`](MILESTONE1_REVIEW.md) holds the corrected SQL for every database object.
- [`PROJECT_GUIDE.md`](PROJECT_GUIDE.md) holds the step-by-step build order, the sample-data recipe, the test script and the SQL for each screen.

---

## 1. Introduction

### 1.1 Purpose
This SRS defines the functional, data and non-functional requirements of an OLTP system for organizing sports tournaments. Each requirement carries a stable ID (FR-xx, NFR-xx). The team uses those IDs to divide the work, track progress and show the grader how every rule is enforced by the database and proven by a test.

### 1.2 Scope
The system manages:
- disciplines (sports and their tennis events)
- venues and courts
- entries (teams, doubles pairs and singles players) and their players
- tournaments in **round-robin** or **knockout** format
- registration, **ranking-based seeding and knockout draws**
- court-aware match scheduling with rest rules
- results recorded with the umpire
- automatic standings and player statistics

Football, cricket and basketball are carried over from Milestone 1. **Tennis singles, doubles and team events** were added from the interview with the IBA tennis coach.

**Problem addressed.** About half of tournament work is still manual, and local and smaller ranking tournaments are run entirely by hand (Q6–Q7). The quality of a draw depends on how experienced the organizer is (Q5). The system puts entries, rankings, draws, schedules and results in one database that **enforces the organizer's rules automatically**.

**Significance.** The coach finds the current process workable (Q17, Q19) but expects tournament management to move to software (Q18). The system is therefore positioned as an improvement in consistency and reliability for local and university tournaments, not as a fix for a broken process.

### 1.3 Definitions
| Term | Meaning |
|---|---|
| **Discipline** | A row in `sport`: a sport, or one tennis event (Singles, Doubles, Team), with its own rules. |
| **Entry** | A row in `team`: whatever competes in a match. That's a squad (football, cricket, basketball, tennis team), a doubles pair, or a single tennis player. |
| **Entry contact** | The person responsible for an entry: the team manager, one doubles partner, or the singles player (`team.manager_name`, `team.manager_email`). |
| **Format** | `round_robin` (every entry meets every other once, ranked on a points table) or `knockout` (the loser is eliminated, ranked on a bracket). |
| **Seed** | An entry's position in the draw, derived from its players' rankings. Seed 1 is the strongest. |
| **Draw** | The first-round pairings of a knockout: seed 1 v last seed, seed 2 v second-last, and so on. |
| **Round** | A knockout stage (1 = first round). Every entry plays at most once per round. |
| **Score unit** | What a match score counts for each discipline: goals, runs, points, **sets** (tennis singles and doubles) or **rubbers** (individual matches within a tennis team tie). |
| **Umpire** | The official who records the score (Q15). Their name is stored on every result. |
| **Q1–Q20** | Answers in [`interview_transcript.md`](interview_transcript.md). |
| **M1** | The Milestone 1 report, `report.pdf`. |

### 1.4 References
1. `Fall26_CS341_Course Project Details_2.pdf`: the course brief (requirements, report format, submission).
2. `report.pdf`: Milestone 1 (ERD, schema, DDL, sample data).
3. `docs/interview_transcript.md`: interview with the IBA tennis coach (7 min 38 s).
4. `docs/MILESTONE1_REVIEW.md` and `docs/PROJECT_GUIDE.md`.

### 1.5 How the team uses this document
- **Owners:**
  - **A** owns tables, constraints, sample data, normalization and screens S3–S5.
  - **B** owns triggers, seeding and the draw, and screens S7–S8.
  - **C** owns the other procedures, the views and screens S1, S2, S6 and S9.
  - The mapping is in `PROJECT_GUIDE.md` §1; put your names against the letters there.
- **Done** means: the enforcing object exists in `sql/` (the owner's file), its test in `sql/06_tests.sql` prints `PASS`, and, if it has a screen, the screen works. When a requirement is done, change its ☐ to ✅ in a commit named like `SRS: FR-21 done (T7 passes)`.
- **Changing a requirement:** edit this SRS first, then update the guide and review if they're affected, and add a line to the change log (§11). Discuss before changing anything marked **Must**.
- **Reading the IDs:**
  - **T1–T25** are the tests (`PROJECT_GUIDE.md` §3 Step 5).
  - **S1–S9** are the screens (`PROJECT_GUIDE.md` §4).
  - **B1–B16** are the Milestone 1 bugs being fixed (`MILESTONE1_REVIEW.md` §5).

**Priority:**
- **Must:** needed for a complete, gradeable submission.
- **Should:** clearly strengthens the grade.
- **Could:** only if time allows.

---

## 2. Overall description

### 2.1 Product perspective
A standalone, three-tier web application:

```mermaid
flowchart LR
    U["Browser<br/>React UI"] -- "HTTP / JSON" --> API["Express API<br/>Node.js"]
    API -- "pg pool, parameterized SQL, CALL" --> DB[("PostgreSQL 18<br/>tournament_db")]
    DB -- "rows, or RAISE EXCEPTION message" --> API
```

All business rules live **in the database**: constraints, triggers and stored procedures. The UI and API are thin, so any client is held to the same rules.

### 2.2 Product functions (summary)
1. Manage disciplines, venues (courts, surface), entries and players (rankings).
2. Create tournaments with a format, dates, sponsorship budget and prize money.
3. Register and withdraw entries.
4. Seed entries by ranking and generate the knockout draw.
5. Schedule, reschedule and cancel matches, with court, rest and format rules enforced.
6. Record results with the umpire, which updates the standings automatically.
7. Record player statistics, and show the points table, bracket, fixtures and leaderboards.

### 2.3 User classes
| User class | Who (from the interview) | Main tasks |
|---|---|---|
| **Admin (organizer)** | The coach acting as tournament organizer (Q3), or IBA sports staff | Venues; tournaments; seeding and draw; scheduling; results and stats |
| **Entry contact** | A team manager, a doubles partner (pairs form themselves, Q12) or a singles player | Maintain their entry and roster (including rankings); register or withdraw; view their fixtures |
| **Viewer** (either role) | Players, spectators | Points tables, brackets, fixtures, leaderboards |

### 2.4 Operating environment
- PostgreSQL 18, with pgAdmin 4 for administration.
- Node.js 22: Express plus `pg` for the API, React plus Vite for the UI.
- Runs locally on Windows 11 (a lab or student laptop) in a current desktop browser.

### 2.5 Constraints (from the course brief)
- **C-1:** OLTP system on a **relational PostgreSQL** database, with CRUD, **stored procedures and triggers**.
- **C-2:** **6–8 entities**, with an ER model in Crow's Foot notation, normalized to **3NF**, plus DDL with constraints. The design has 8 tables, so every new requirement is met with columns, CHECKs, triggers or procedures, never a new table.
- **C-3:** The report follows the 8-section format, and the submission includes the SQL, a **video** proof of the interview, a code ZIP, the report and a 2–3 minute demo video.
- **C-4:** A team of 3, with individual contributions visible.
- **C-5:** Final deadline 10 Dec 2026, with no extensions.

### 2.6 Assumptions and dependencies
- **A-1:** Rankings are typed in by entry contacts or the admin. There's no live link to the federation (Q3, Q11).
- **A-2:** A person who enters two events, such as singles and doubles, has one player row per entry.
- **A-3:** Times are local Karachi time (`TIMESTAMP` without time zone).
- **A-4:** All sample data is simulated, with dates relative to `CURRENT_DATE` so it always looks current.
- **A-5:** One organization runs the system, so there is no multi-tenancy.

### 2.7 Out of scope
| Item | Reason |
|---|---|
| User accounts and passwords | A role switcher is enough for the demo, and a user table would make 9 tables. |
| Itemized expenses: court rental, officials' fees, balls, trophies (Q4) | They need an expense table (9 tables). Only the budget and prize-money totals are kept. |
| Point-by-point or set-by-set score sheets (Q15) | They'd break 1NF as text, or need a set table. The final score is stored as sets or rubbers won. |
| Byes for knockout draws whose size isn't 4, 8 or 16 | Following Q9, such tournaments use round robin. |
| Rest rules for one person across different entries (Q14) | See A-2. Rest is enforced per entry. |
| Surface per court (Q13) | Surface is stored per venue. |
| Men's and women's category rules (Q10) | The format depends on the number of entries, not the category (Q10). The category goes in the tournament name. |
| Ticketing, payments, referee pay | Not needed for the tournament workflow. |

---

## 3. Functional requirements

Each row shows: ID, requirement, priority (Pri), source, the object that enforces it, the screen, the test, the owner, and Done (☐ / ✅).

### 3.1 Access
| ID | The system shall … | Pri | Source | Enforced by | Screen | Test | Owner | Done |
|---|---|---|---|---|---|---|---|---|
| FR-01 | let a user start as **Admin** or as the **contact of one entry**, without a password | Must | M1 §1.1 | App | S1 | — | C | ✅ |
| FR-02 | let an entry contact edit only their own entry and roster | Should | M1 §1.1 | App | S4, S5 | — | A | ✅ |

### 3.2 Disciplines
| ID | The system shall … | Pri | Source | Enforced by | Screen | Test | Owner | Done |
|---|---|---|---|---|---|---|---|---|
| FR-03 | store for every discipline its maximum entry size, points for a win, draw and loss, whether draws are allowed, its match duration and its score unit | Must | M1, Q8, Q14, Q15 | `sport` columns + CHECKs | — | — | A | ✅ |
| FR-04 | support tennis **singles, doubles and team** events, whose entries hold 1, 2 and up to 6 players | Must | Q8, Q12, Q2 | `sport` rows, `trg_roster_limit` | S4, S5 | T1 | A | ✅ |

### 3.3 Venues
| ID | The system shall … | Pri | Source | Enforced by | Screen | Test | Owner | Done |
|---|---|---|---|---|---|---|---|---|
| FR-05 | let the admin create, view, edit and delete venues, each with city, capacity, **number of courts** and **surface** (synthetic, clay, grass, hard) | Must | Q4, Q13 | `venue` | S3 | — | A | ✅ |
| FR-06 | refuse to delete a venue that has matches | Must | M1 | FK `ON DELETE RESTRICT` | S3 | T23 | A | ✅ |

### 3.4 Entries and players
| ID | The system shall … | Pri | Source | Enforced by | Screen | Test | Owner | Done |
|---|---|---|---|---|---|---|---|---|
| FR-07 | let users create, view, edit and delete entries in exactly one discipline, with a name unique within that discipline and a unique contact email | Must | M1, Q8 | `team`, FK, `UNIQUE` | S4 | — | A | ✅ |
| FR-08 | never change an entry's discipline after it has been created | Should | B15 | App (UPDATE excludes `sport_id`) | S4 | — | A | ✅ |
| FR-09 | let users add, edit and remove players with date of birth, position, an optional jersey number (0–99, unique within the entry) and an optional **ranking** | Must | M1, Q11 | `player`, CHECK, `UNIQUE` | S5 | T2 | A | ✅ |
| FR-10 | reject a player when the entry is already at its discipline's maximum. This includes moving a player in from another entry, and two users adding at the same moment. | Must | Q12, B7 | `trg_roster_limit` (with a `FOR UPDATE` lock) | S5 | T1 | B | ✅ |
| FR-11 | refuse to delete a player who has statistics, or an entry that has matches | Must | B14 | FK `ON DELETE RESTRICT` | S4, S5 | T23 | A | ✅ |

### 3.5 Tournaments
| ID | The system shall … | Pri | Source | Enforced by | Screen | Test | Owner | Done |
|---|---|---|---|---|---|---|---|---|
| FR-12 | let the admin create a tournament with discipline, name, start and end dates, **format** (knockout or round robin), **sponsorship budget** and **prize money** | Must | Q4, Q8–Q10 | `tournament` | S6 | — | C | ✅ |
| FR-13 | reject prize money greater than the sponsorship budget | Must | Q4 | CHECK | S6 | T21 | A | ✅ |
| FR-14 | move a tournament from **upcoming** to **ongoing** when its first result is recorded, and to **completed** only once no scheduled matches remain; it can be cancelled from upcoming or ongoing | Must | M1, B1, B9 | `sp_record_result`, `sp_complete_tournament`, CHECK | S6 | T4, T22 | C | ✅ |
| FR-15 | allow details and format to be edited only while upcoming; a tournament with completed matches is cancelled, not deleted | Should | Q9, B2 | S6 UPDATE condition, `trg_a_lock_completed_match` | S6 | T18 | C | ✅ |

### 3.6 Registration
| ID | The system shall … | Pri | Source | Enforced by | Screen | Test | Owner | Done |
|---|---|---|---|---|---|---|---|---|
| FR-16 | register an entry only for a tournament of its own discipline, and only while it is upcoming, including after fixtures have been scheduled | Must | M1, B1 | `sp_register_team` | S6 | T3, T4 | C | ✅ |
| FR-17 | allow an entry to withdraw only before the start, and only if it has no active fixtures | Should | B13 | `sp_withdraw_team` | S6 | T5 | C | ✅ |

### 3.7 Seeding and draw
| ID | The system shall … | Pri | Source | Enforced by | Screen | Test | Owner | Done |
|---|---|---|---|---|---|---|---|---|
| FR-18 | seed every entry of an upcoming tournament by the best ranking among its players, with unranked entries last | Must | Q11 | `sp_seed_entries` | S7 | T13 | B | ✅ |
| FR-19 | generate the first knockout round (seed 1 v last, seed 2 v second-last, …) spread across the venue's courts and then the next time slots. This works only for an upcoming knockout with 4, 8, 16 … entries and no existing draw. | Must | Q5, Q7, Q9, Q11 | `sp_make_knockout_draw` | S7 | T14 | B | ✅ |

### 3.8 Scheduling
| ID | The system shall … | Pri | Source | Enforced by | Screen | Test | Owner | Done |
|---|---|---|---|---|---|---|---|---|
| FR-20 | schedule a match between two different registered entries, at a venue, court and round, within the tournament's dates | Must | M1, B10 | `sp_schedule_match`, `trg_validate_match`, CHECK | S7 | T6, T10 | C | ✅ |
| FR-21 | never place two overlapping matches on the same court of a venue, using each discipline's match duration | Must | Q14, B5 | `trg_validate_match` | S7 | T7 | B | ✅ |
| FR-22 | let an entry play at most one match per day within a tournament | Must | Q14 | `trg_validate_match` | S7 | T8 | B | ✅ |
| FR-23 | require an entry to rest at least as long as its previous match before a match in another tournament | Should | Q14 | `trg_validate_match` | S7 | T9 | B | ✅ |
| FR-24 | in a round robin, let each pair of entries meet only once | Must | Q9 | `trg_validate_match` | S7 | T11 | B | ✅ |
| FR-25 | in a knockout, never schedule an entry that has lost, and let each entry play at most once per round | Must | Q8 | `trg_validate_match` | S7 | T12 | B | ✅ |
| FR-26 | always create a new match as **scheduled**, with no score | Must | B3 | `trg_validate_match` | — | T19 | B | ✅ |
| FR-27 | let the admin reschedule or cancel a scheduled match, re-checking every scheduling rule on a reschedule | Must | M1 | `trg_validate_match` | S7 | T7 | B | ✅ |
| FR-28 | show which courts at a venue are free at a given time | Could | Q4 | S7 query | S7 | — | B | ✅ |

### 3.9 Results and standings
| ID | The system shall … | Pri | Source | Enforced by | Screen | Test | Owner | Done |
|---|---|---|---|---|---|---|---|---|
| FR-29 | record a final score in the discipline's score unit together with the **umpire's name**, marking the match completed | Must | Q15 | `sp_record_result`, CHECK | S8 | T16 | C | ✅ |
| FR-30 | reject a level score where the discipline doesn't allow draws or the tournament is a knockout | Must | Q8, B6 | `sp_record_result` | S8 | T15 | C | ✅ |
| FR-31 | on completion, update both entries' played, won, drawn, lost and points automatically, using the discipline's points rules | Must | M1 | `trg_update_standings` (AFTER) | S6 | T17 | B | ✅ |
| FR-32 | never allow a completed match to be modified or deleted | Must | Q16, B2 | `trg_a_lock_completed_match` | S7, S8 | T18 | B | ✅ |
| FR-33 | save a result and its statistics together or not at all (one transaction) | Should | — | API transaction | S8 | — | B | ✅ |

### 3.10 Statistics and views
| ID | The system shall … | Pri | Source | Enforced by | Screen | Test | Owner | Done |
|---|---|---|---|---|---|---|---|---|
| FR-34 | record per-player statistics, from a fixed list of stat types, only for completed matches and only for players of the two entries | Must | M1, B11 | `trg_validate_match_stat`, CHECK | S8 | T20 | B | ✅ |
| FR-35 | let the admin edit and delete individual statistic rows | Should | M1 | `match_stat` | S8 | — | B | ✅ |
| FR-36 | show upcoming fixtures (future only) and the latest results on a dashboard | Must | B12 | `v_upcoming_fixtures` | S2 | — | C | ✅ |
| FR-37 | show a ranked **points table** for round-robin tournaments | Must | M1 | `v_points_table` | S6 | T17 | C | ✅ |
| FR-38 | show a **bracket** by round, with seeds, for knockout tournaments | Must | Q8, Q11 | S6 bracket query | S6 | — | C | ✅ |
| FR-39 | show the top 10 performers per tournament and stat type | Should | M1 | `v_top_performers` | S9 | — | C | ✅ |
| FR-40 | show the database's own error message whenever an action is rejected | Must | — | API error handler | All | — | B | ✅ |

---

## 4. Use cases

Each use case lists its main flow (the numbered steps) and its alternate flows (where it can fail, and how). An error message comes straight from the database, as `RAISE EXCEPTION` or a constraint name.

**UC-01 Register an entry** *(entry contact or admin; FR-16, FR-17)*
1. The user opens a tournament (S6), sees the entries that could register, and picks one.
2. The system runs `CALL sp_register_team(tournament, entry)`.
3. The entry appears with zeroed standings.

*Alternates:*
- The discipline differs → "Team sport does not match the tournament sport".
- The tournament isn't upcoming → "Registration is closed".
- The entry is already registered → primary-key violation.

**UC-02 Seed and make the knockout draw** *(admin; FR-18, FR-19)*
1. On S7, the admin picks the venue and start time and presses **Make draw**.
2. The system runs `sp_make_knockout_draw`. That seeds the entries by ranking, pairs seed 1 v last, and creates the round-1 matches across the courts.
3. The bracket (S6) shows round 1 with seeds.

*Alternates:*
- Not a knockout, or not upcoming → rejected.
- The entry count isn't 4, 8, 16 … → "use round robin instead" (Q9).
- A draw already exists → rejected.

**UC-03 Schedule a match** *(admin; FR-20 to FR-27)*
1. On S7, the admin picks two entries, a venue, a court, a round and a time.
2. The system runs `CALL sp_schedule_match(…)`.
3. The match shows as scheduled.

*Alternates:*
- An unregistered entry.
- A date outside the tournament.
- The court is busy.
- An entry's second match that day.
- Rest not respected.
- A round-robin pair meeting again.
- An eliminated entry, or an entry twice in a round.

Each is rejected with its own message.

**UC-04 Record a result** *(admin; FR-29 to FR-34)*
1. On S8, the admin enters both scores, the umpire and optional player stats, then saves.
2. Inside one transaction, the system runs `CALL sp_record_result(…)` and the stat INSERTs.
3. The standings and bracket update, and the tournament becomes ongoing if this was its first result.

*Alternates:*
- The match isn't scheduled.
- A draw where none is allowed.
- No umpire.
- A stat for a player outside the match, or an unknown stat type.

Any failure rolls the whole save back.

**UC-05 Manage a roster** *(entry contact; FR-09 to FR-11)*
1. On S5, the user adds, edits or removes players and sets their rankings.

*Alternates:*
- The entry is full: a 3rd doubles partner, a 7th team player.
- A duplicate jersey number.
- Deleting a player who has stats.

**UC-06 Complete a tournament** *(admin; FR-14)*
1. On S6, the admin presses **Complete**.
2. The system runs `CALL sp_complete_tournament(id)`, and the status becomes completed.

*Alternates:*
- The tournament isn't ongoing.
- Scheduled matches remain.

---

## 5. Data requirements

### 5.1 Data dictionary (8 tables)
`→` marks a foreign key. Every table has the primary key shown first. Full DDL: `MILESTONE1_REVIEW.md` §5–6.

**sport** (discipline)
| Column | Type | Constraints / meaning |
|---|---|---|
| sport_id | SERIAL | PK |
| name | VARCHAR(50) | NOT NULL, UNIQUE (e.g. "Tennis Doubles") |
| max_roster | INT | NOT NULL, > 0: maximum players per entry (squad size) |
| points_win / points_draw / points_loss | INT | NOT NULL, ≥ 0 (defaults 3 / 1 / 0); win ≥ draw ≥ loss |
| allows_draw | BOOLEAN | NOT NULL, default TRUE (FALSE for tennis and basketball) |
| match_duration_minutes | INT | NOT NULL, 15–600, default 120 |
| score_unit | VARCHAR(20) | NOT NULL, one of goals, runs, points, sets, rubbers |

**venue**
| Column | Type | Constraints / meaning |
|---|---|---|
| venue_id | SERIAL | PK |
| name, city | VARCHAR(100), VARCHAR(50) | NOT NULL; UNIQUE (name, city) |
| capacity | INT | NOT NULL, > 0 |
| courts | INT | NOT NULL, > 0, default 1: courts that can host matches at the same time |
| surface | VARCHAR(15) | NULL, or one of synthetic, clay, grass, hard (Q13) |

**team** (entry)
| Column | Type | Constraints / meaning |
|---|---|---|
| team_id | SERIAL | PK |
| sport_id | INT | → sport, NOT NULL, ON DELETE RESTRICT |
| name | VARCHAR(100) | NOT NULL; UNIQUE (sport_id, name) |
| city | VARCHAR(50) | NOT NULL |
| manager_name | VARCHAR(100) | NOT NULL: the entry contact |
| manager_email | VARCHAR(120) | NOT NULL, UNIQUE, basic email format CHECK |

**player**
| Column | Type | Constraints / meaning |
|---|---|---|
| player_id | SERIAL | PK |
| team_id | INT | → team, NOT NULL, ON DELETE CASCADE |
| name | VARCHAR(100) | NOT NULL |
| dob | DATE | NOT NULL, before today |
| position | VARCHAR(50) | NULL (e.g. Forward, Bowler, Singles) |
| jersey_no | INT | NULL or 0–99; UNIQUE (team_id, jersey_no) |
| ranking | INT | NULL (unranked) or > 0; used for seeding (Q11) |

**tournament**
| Column | Type | Constraints / meaning |
|---|---|---|
| tournament_id | SERIAL | PK |
| sport_id | INT | → sport, NOT NULL, ON DELETE RESTRICT |
| name | VARCHAR(120) | NOT NULL; UNIQUE (sport_id, name) |
| start_date, end_date | DATE | NOT NULL; end_date ≥ start_date |
| status | VARCHAR(15) | NOT NULL, upcoming, ongoing, completed or cancelled (default upcoming) |
| format | VARCHAR(12) | NOT NULL, round_robin or knockout (default round_robin) |
| sponsorship_budget, prize_money | NUMERIC(12,2) | NOT NULL, ≥ 0; prize_money ≤ sponsorship_budget (Q4) |

**tournament_team** (registration and standings)
| Column | Type | Constraints / meaning |
|---|---|---|
| tournament_id, team_id | INT | PK (both); → tournament and → team, ON DELETE CASCADE |
| played, won, drawn, lost, points | INT | NOT NULL, ≥ 0, default 0; played = won + drawn + lost; trigger-maintained |
| seed | INT | NULL or > 0; UNIQUE (tournament_id, seed) |

**match**
| Column | Type | Constraints / meaning |
|---|---|---|
| match_id | SERIAL | PK |
| tournament_id | INT | → tournament, NOT NULL, ON DELETE CASCADE |
| venue_id | INT | → venue, NOT NULL, ON DELETE RESTRICT |
| court_no | INT | NOT NULL, > 0, default 1; ≤ venue.courts (trigger) |
| round_no | INT | NOT NULL, > 0, default 1 |
| home_team_id, away_team_id | INT | → team, NOT NULL, ON DELETE RESTRICT; home ≠ away |
| match_datetime | TIMESTAMP | NOT NULL, within the tournament dates (trigger) |
| home_score, away_score | INT | NULL or ≥ 0 |
| umpire_name | VARCHAR(100) | NULL until completed (Q15) |
| status | VARCHAR(15) | NOT NULL, scheduled, completed or cancelled (default scheduled); a completed match needs both scores and an umpire; any other match has no score |

**match_stat**
| Column | Type | Constraints / meaning |
|---|---|---|
| match_id | INT | PK part; → match, ON DELETE CASCADE |
| player_id | INT | PK part; → player, ON DELETE RESTRICT |
| stat_type | VARCHAR(30) | PK part; one of goals, assists, runs, wickets, catches, points, rebounds, aces, double_faults, sets_won, rubbers_won |
| stat_value | INT | NOT NULL, ≥ 0 |

Normalization: every determinant is a candidate key, so the tables are in BCNF and therefore 3NF. The documented exceptions are the derived columns `points` and `played`; see `MILESTONE1_REVIEW.md` §4.

### 5.2 Lifecycles

```mermaid
stateDiagram-v2
    [*] --> upcoming : tournament created
    upcoming --> ongoing : first result recorded
    ongoing --> completed : sp_complete_tournament, no scheduled matches left
    upcoming --> cancelled : admin cancels
    ongoing --> cancelled : admin cancels
    completed --> [*]
    cancelled --> [*]
```

```mermaid
stateDiagram-v2
    [*] --> scheduled : sp_schedule_match or sp_make_knockout_draw
    scheduled --> scheduled : rescheduled, all rules re-checked
    scheduled --> completed : sp_record_result with score and umpire
    scheduled --> cancelled : admin cancels
    completed --> [*] : final, cannot be edited or deleted
    cancelled --> [*]
```

### 5.3 Database objects
| Kind | Objects |
|---|---|
| Triggers (5) | `trg_roster_limit`, `trg_validate_match`, `trg_a_lock_completed_match`, `trg_update_standings`, `trg_validate_match_stat` |
| Procedures (7) | `sp_register_team`, `sp_withdraw_team`, `sp_seed_entries`, `sp_make_knockout_draw`, `sp_schedule_match`, `sp_record_result`, `sp_complete_tournament` |
| Views (3) | `v_points_table`, `v_upcoming_fixtures`, `v_top_performers` |
| Indexes (5) | `idx_match_tournament`, `idx_match_venue_court_time`, `idx_match_home_team`, `idx_match_away_team`, `idx_player_team` |

---

## 6. External interface requirements

### 6.1 User interface (SQL for each screen: `PROJECT_GUIDE.md` §4)
| Screen | Purpose | Users |
|---|---|---|
| S1 Role select | Start as Admin or as an entry contact | All |
| S2 Dashboard | Upcoming fixtures and latest results | All |
| S3 Venues | Venues, courts, surfaces | Admin |
| S4 Entries | Teams, pairs, singles players | Admin, entry contact |
| S5 Roster | Players and rankings | Entry contact |
| S6 Tournaments | Create and edit; register and withdraw; points table or bracket; complete or cancel | Admin, entry contact |
| S7 Fixtures and draw | Seed, make the draw, schedule, reschedule, cancel | Admin |
| S8 Record result | Score, umpire, stats | Admin |
| S9 Leaderboards | Top performers per stat | All |

The UI requirements:
- **UI-1:** Every form shows the database error from FR-40 next to the action that caused it.
- **UI-2:** Score inputs are labeled with the discipline's score unit (sets, rubbers, goals …).
- **UI-3:** The layout is plain and readable, using a classless stylesheet (Pico.css).

### 6.2 Software interface
- The API talks to PostgreSQL 18 through `pg` (node-postgres) using a connection pool.
- Every query is parameterized (`$1, $2 …`).
- Procedures are invoked with `CALL`.
- Credentials are read from `server/.env`.

### 6.3 Communications
The browser talks to the API over HTTP/JSON on localhost. Errors return HTTP 400 with `{ "error": "<database message>" }`.

---

## 7. Non-functional requirements

| ID | Category | Requirement | How it's met | Owner | Done |
|---|---|---|---|---|---|
| NFR-01 | Integrity | Every business rule is enforced inside the database, so no client can bypass it. | Constraints, triggers and procedures (§3) | All | ✅ |
| NFR-02 | Normalization | Every table is in 3NF (BCNF), except the documented derived standings columns. | FD table, review §4 | A | ✅ |
| NFR-03 | Concurrency | Two users can't jointly exceed an entry's size, and multi-step writes are atomic. | `SELECT … FOR UPDATE` in `trg_roster_limit`; transaction in S8 | B | ✅ |
| NFR-04 | Security | No SQL is built by string concatenation, and no credentials are committed to git. | Parameterized queries; `.env` in `.gitignore`, `.env.example` committed | B | ✅ |
| NFR-05 | Performance | Clash checks and screen queries use indexes, and every screen loads in under 1 s on the sample data. | The 5 indexes (§5.3) | A | ✅ |
| NFR-06 | Reproducibility | The database rebuilds from scratch with one command (`setup`), with no errors, and the sample data always looks current. | `setup.bat`/`setup.sh`, `ON_ERROR_STOP`; dates relative to `CURRENT_DATE` | A | ✅ |
| NFR-07 | Maintainability | Rules are data where possible, and the naming is consistent. | `sport` columns; the `fn_`, `trg_`, `sp_`, `v_` and `idx_` prefixes | All | ✅ |
| NFR-08 | Usability | A first-time user can complete the demo journey without help. | UI-1 to UI-3; demo script in guide §7 | C | ☐ |

---

## 8. Acceptance criteria

The system is ready to submit when all of these hold:
1. `setup.bat` / `setup.sh` rebuilds `tournament_db` from `sql/01`–`05` with **no errors**.
2. `sql/06_tests.sql` prints **PASS for every test T1–T25**. Paste the output into report §5.
3. Every **Must** requirement in §3 and §7 is ✅.
4. The demo journey in `PROJECT_GUIDE.md` §7 runs end to end in the app, including the rejected actions.
5. The submission checklist in `PROJECT_GUIDE.md` §7 is complete, including the **video** proof of the interview.

---

## 9. Traceability

### 9.1 Interview → requirements (use this for report §2, "how the interview influenced the system")
| Interview | Point made | Requirements |
|---|---|---|
| Q2 | He's taking a university team to a competition | FR-04 (tennis team event) |
| Q3 | Organizes local, national and ranking tournaments | FR-09 (rankings), FR-18 |
| Q4 | A sponsorship budget covers every expense, including prize money; court rental is a major cost | FR-12, FR-13, FR-05 (courts), FR-28 |
| Q5 | Draw-making depends on the organizer's experience | FR-19 |
| Q6–Q7 | About half is manual; local events run by hand; draws are electronic at national level | §1.2 problem statement, FR-19 |
| Q8 | Singles, doubles and team events; knockout; winners advance | FR-04, FR-12, FR-25, FR-30, FR-38 |
| Q9 | Round robin when there are too few entries for a draw | FR-12, FR-19, FR-24 |
| Q10 | The format depends on the number of entries, not the category | FR-12; categories out of scope (§2.7) |
| Q11 | Draws follow rankings | FR-09, FR-18, FR-19, FR-38 |
| Q12 | Pairs form themselves; organizers make the draw | FR-04, FR-10, FR-19 |
| Q13 | Synthetic, clay and grass surfaces | FR-05 |
| Q14 | One match a day per event; 3 or 5 sets; recovery about the length of the previous match | FR-03, FR-21, FR-22, FR-23 |
| Q15 | Umpires record the score on a score sheet | FR-03 (score unit), FR-29 |
| Q16 | Score disputes are rare | FR-32 |
| Q17–Q19 | The current process is satisfactory; software is the future | §1.2 significance |

### 9.2 Guide business rules (R1–R20) → requirements
| Rule | Requirements |
|---|---|
| R1 | FR-07 |
| R2 | FR-04, FR-10 |
| R3 | FR-09 |
| R4 | FR-16 |
| R5 | FR-17 |
| R6 | FR-12, FR-19 |
| R7 | FR-18, FR-19 |
| R8 | FR-25 |
| R9 | FR-24 |
| R10 | FR-20 |
| R11 | FR-21 |
| R12 | FR-22, FR-23 |
| R13 | FR-30 |
| R14 | FR-29 |
| R15 | FR-31 |
| R16 | FR-32 |
| R17 | FR-13 |
| R18 | FR-34 |
| R19 | FR-14 |
| R20 | FR-06, FR-11 |

---

## 10. Open issues
| # | Issue | Owner | Status |
|---|---|---|---|
| OI-1 | Coach's name: the transcript says "Imad", `intervieweedetails.md` says "Eibad Sarwar". Confirm before the report. | C | Open |
| OI-2 | Proof of interview must be a **video**, and only audio exists. Record a short video follow-up, and ask the instructor whether the audio is acceptable. | C | Open |
| OI-3 | Keep `tournament_team.played`, or compute it in the view? (Review A4.) | A | **Closed**: kept as a documented derived column with `CHECK (played = won + drawn + lost)` |
| OI-4 | Implement the optional score-difference tie-breaker? (Review §5.11.) | B | Open |
| OI-5 | Assign names to owners A, B and C (`PROJECT_GUIDE.md` §1). | All | **Closed**: A Omer Qazi, B Junaid Ahmed, C Muhammad Ismail |

## 11. Change log
| Version | Date | Change | By |
|---|---|---|---|
| 1.0 | 2026-12-07 | Baseline: M1 scope, plus the review fixes and the tennis requirements from the coach interview | Team |
| 1.1 | 2026-12-08 | `sql/` split into one file per owner with a one-command `setup`; schema, sample data and A's tests done (FR-03, FR-06, FR-11, FR-13, NFR-06); OI-3 closed; T24–T25 added | A |
| 1.2 | 2026-12-08 | B's database objects done: 5 triggers, `sp_seed_entries`, `sp_make_knockout_draw`; tests T1, T6–T14, T17–T20 pass. FR-26 done; the database side of FR-10, FR-18–FR-25, FR-27, FR-31, FR-32 and FR-34 passes, and they are ticked once their screens work | B |
| 1.3 | 2026-12-08 | C's database objects done: 5 procedures and 3 views; tests T3–T5, T15, T16, T22 and view checks V1–V3 pass. The database side of FR-14, FR-16, FR-17, FR-20, FR-29, FR-30, FR-36, FR-37 and FR-39 passes, and they are ticked once their screens work | C |
| 1.4 | 2026-12-09 | All nine screens built (S3–S5 A, S7–S8 B, S1, S2, S6, S9 C). FR-01–FR-40 done: each screen's routes were exercised against `tournament_db`, including the rejected actions. NFR-01–NFR-05 and NFR-07 done; NFR-08 waits for a first-time user to run the demo journey | Team |
