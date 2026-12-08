# Report draft: data modeling (§4) and schema / normalization (§5)

Owner: A. This text is ready to paste into the report. The DDL it describes is `sql/01_schema.sql`, and the evidence comes from `sql/06_tests.sql`, section A.

---

## 4. Data modeling

### 4.1 Entities

| Entity | Meaning | Key attributes |
|---|---|---|
| **Sport (discipline)** | A competition type and its rules. Football, Cricket and Basketball, plus Tennis Singles, Tennis Doubles and Tennis Team (from the interview, Q8). | max_roster, points for a win/draw/loss, allows_draw, match_duration_minutes, score_unit |
| **Venue** | A ground, arena or tennis centre | city, capacity, courts, surface (Q13) |
| **Team (entry)** | Whatever enters a tournament: a club, a squad, a doubles pair or a single player | name, city, contact name and email |
| **Player** | A person on one entry's roster | dob, position, jersey_no (optional), ranking (Q11) |
| **Tournament** | One competition in one discipline | dates, status, format (knockout or round robin), sponsorship budget, prize money (Q4) |
| **Match** | One fixture between two entries on one court | date and time, court, round, scores, umpire (Q15), status |
| **Tournament_Team** *(associative)* | An entry's registration in a tournament, with its standings | seed, played, won, drawn, lost, points |
| **Match_Stat** *(associative)* | One figure for one player in one match | stat_type, stat_value |

The system has 6 strong entities and 2 associative entities, so 8 tables, which is within the brief's 6–8.

**Why tennis needs no new tables.** Singles, doubles and team events are three rows in `sport`, with maximum entry sizes of 1, 2 and 6. A doubles pair that the players formed themselves (Q12) is one `team` row with exactly two players. The existing roster trigger enforces "one player" or "a pair". The existing same-discipline check stops a pair from entering a singles draw.

### 4.2 Relationships, cardinality and participation

| Relationship | Cardinality | Participation |
|---|---|---|
| Sport **has** Entry | 1 : N | An entry must belong to exactly one sport (total). A sport may have no entries yet (partial). |
| Sport **is played in** Tournament | 1 : N | A tournament has exactly one sport (total). A sport may have no tournaments (partial). |
| Entry **has** Player | 1 : N | A player belongs to exactly one entry (total). An entry may be empty while it's being set up (partial); the maximum is `sport.max_roster`. |
| Entry **registers in** Tournament | M : N, resolved by Tournament_Team | Partial on both sides |
| Tournament **contains** Match | 1 : N | A match belongs to exactly one tournament (total) |
| Venue **hosts** Match | 1 : N | A match is at exactly one venue (total) |
| Entry **plays home / away in** Match | 1 : N (two relationships) | A match has exactly one home and one away entry, and they must be different |
| Player **records** Stat **in** Match | M : N, resolved by Match_Stat | Partial on both sides |

### 4.3 ERD (Crow's Foot)

GitHub draws this automatically. To include it in the report, screenshot it or export it from the Mermaid live editor. `||` means "exactly one" (mandatory) and `o{` means "zero or many".

```mermaid
erDiagram
    SPORT ||--o{ TEAM : "has entries"
    SPORT ||--o{ TOURNAMENT : "is played in"
    TEAM ||--o{ PLAYER : "has on roster"
    TOURNAMENT ||--o{ TOURNAMENT_TEAM : "registers"
    TEAM ||--o{ TOURNAMENT_TEAM : "is registered in"
    TOURNAMENT ||--o{ MATCH : "contains"
    VENUE ||--o{ MATCH : "hosts"
    TEAM ||--o{ MATCH : "plays home"
    TEAM ||--o{ MATCH : "plays away"
    MATCH ||--o{ MATCH_STAT : "has"
    PLAYER ||--o{ MATCH_STAT : "records"

    SPORT {
        int sport_id PK
        varchar name UK
        int max_roster
        int points_win
        int points_draw
        int points_loss
        boolean allows_draw
        int match_duration_minutes
        varchar score_unit
    }
    VENUE {
        int venue_id PK
        varchar name
        varchar city
        int capacity
        int courts
        varchar surface
    }
    TEAM {
        int team_id PK
        int sport_id FK
        varchar name
        varchar city
        varchar manager_name
        varchar manager_email UK
    }
    PLAYER {
        int player_id PK
        int team_id FK
        varchar name
        date dob
        varchar position
        int jersey_no
        int ranking
    }
    TOURNAMENT {
        int tournament_id PK
        int sport_id FK
        varchar name
        date start_date
        date end_date
        varchar status
        varchar format
        numeric sponsorship_budget
        numeric prize_money
    }
    TOURNAMENT_TEAM {
        int tournament_id PK, FK
        int team_id PK, FK
        int played
        int won
        int drawn
        int lost
        int points
        int seed
    }
    MATCH {
        int match_id PK
        int tournament_id FK
        int venue_id FK
        int court_no
        int round_no
        int home_team_id FK
        int away_team_id FK
        timestamp match_datetime
        int home_score
        int away_score
        varchar umpire_name
        varchar status
    }
    MATCH_STAT {
        int match_id PK, FK
        int player_id PK, FK
        varchar stat_type PK
        int stat_value
    }
```

For the separate **relational schema diagram** the brief asks for ("DB Designer or similar"), run `setup`. Then in pgAdmin, right-click `tournament_db` → **ERD For Database**, and export the image.

---

## 5. Database design

### 5.1 Relational schema

```
sport(sport_id, name, max_roster, points_win, points_draw, points_loss, allows_draw, match_duration_minutes, score_unit)
venue(venue_id, name, city, capacity, courts, surface)
team(team_id, sport_id→sport, name, city, manager_name, manager_email)
player(player_id, team_id→team, name, dob, position, jersey_no, ranking)
tournament(tournament_id, sport_id→sport, name, start_date, end_date, status, format, sponsorship_budget, prize_money)
tournament_team(tournament_id→tournament, team_id→team, played, won, drawn, lost, points, seed)
match(match_id, tournament_id→tournament, venue_id→venue, court_no, round_no, home_team_id→team, away_team_id→team,
      match_datetime, home_score, away_score, umpire_name, status)
match_stat(match_id→match, player_id→player, stat_type, stat_value)
```
The primary key comes first in each relation; `tournament_team` and `match_stat` have composite keys.

### 5.2 Constraints and what they protect

The schema has 37 CHECK constraints, plus PRIMARY KEY, UNIQUE and FOREIGN KEY constraints on every table. The ones that carry business rules:

| Rule | Constraint | Source |
|---|---|---|
| Entry names are unique within a discipline; each entry has its own contact | `UNIQUE (sport_id, name)`, `UNIQUE (manager_email)` | M1 |
| Jersey numbers are unique within an entry, but optional (tennis has none) | nullable `jersey_no`, `UNIQUE (team_id, jersey_no)`; NULLs never collide | Q8 |
| Prize money comes out of the sponsorship budget | `CHECK (prize_money <= sponsorship_budget)` | Q4 |
| Venues have one or more courts with a known surface | `CHECK (courts > 0)`, `CHECK (surface IN ('synthetic','clay','grass','hard'))` | Q4, Q13 |
| Scores mean goals, runs, points, sets or rubbers | `CHECK (score_unit IN (...))` | Q15 |
| A match length between 15 minutes and 10 hours (3- or 5-set matches) | `CHECK (match_duration_minutes BETWEEN 15 AND 600)` | Q14 |
| A win is never worth less than a draw, nor a draw less than a loss | `CHECK (points_win >= points_draw AND points_draw >= points_loss)` | — |
| Every result names the umpire who recorded it | `CHECK (status <> 'completed' OR (home_score, away_score, umpire_name all NOT NULL))` | Q15 |
| A match that hasn't been played has no score | `CHECK (status = 'completed' OR (home_score IS NULL AND away_score IS NULL))` | — |
| Seeds are unique within a tournament | `UNIQUE (tournament_id, seed)` | Q11 |
| Stats come from a fixed list, so 'goals' and 'Goals' can't both exist | `CHECK (stat_type IN (...))` | B11 |
| History can't be deleted from under results | `ON DELETE RESTRICT` on match → venue/team and match_stat → player; deleting a tournament cascades to its matches, but the lock trigger stops that once results exist | B2, B14 |

Rules that depend on other rows can't be CHECKs. Those are triggers and procedures (B and C): the roster size, court clashes, one match a day, the rest period, knockout elimination and standings.

**Indexes.** PostgreSQL indexes primary keys and UNIQUE columns automatically, but not foreign keys. Five indexes cover the joins and trigger look-ups:
- `idx_match_venue_court_time (venue_id, court_no, match_datetime)` for the court-clash check
- `idx_match_home_team`, `idx_match_away_team` for the one-a-day and rest-period checks
- `idx_match_tournament` for fixtures and brackets
- `idx_player_team` for the roster count

### 5.3 Functional dependencies and normalization

| Table | Candidate keys | Non-trivial FDs |
|---|---|---|
| sport | `sport_id`, `name` | `sport_id → name, max_roster, points_win, points_draw, points_loss, allows_draw, match_duration_minutes, score_unit` |
| venue | `venue_id`, `(name, city)` | `venue_id → name, city, capacity, courts, surface` |
| team | `team_id`, `(sport_id, name)`, `manager_email` | `team_id → sport_id, name, city, manager_name, manager_email` |
| player | `player_id` | `player_id → team_id, name, dob, position, jersey_no, ranking` |
| tournament | `tournament_id`, `(sport_id, name)` | `tournament_id → sport_id, name, start_date, end_date, status, format, sponsorship_budget, prize_money` |
| tournament_team | `(tournament_id, team_id)` | `(tournament_id, team_id) → played, won, drawn, lost, points, seed`; also `{won, drawn, lost} → played` (see below) |
| match | `match_id` | `match_id → tournament_id, venue_id, court_no, round_no, home_team_id, away_team_id, match_datetime, home_score, away_score, umpire_name, status` |
| match_stat | `(match_id, player_id, stat_type)` | `(match_id, player_id, stat_type) → stat_value` |

**1NF.** Every attribute is atomic. A player's several stats are separate rows in `match_stat`, not repeated columns. For the same reason, a tennis score is stored as the number of sets (or rubbers) won, not as a string like "6-4 3-6 7-5", which would not be atomic.

**2NF.** Only `tournament_team` and `match_stat` have composite keys. In `tournament_team`, the standings and the seed describe one entry *in one tournament*, so they depend on the whole key. A team's name, for example, depends only on `team_id` and is therefore stored in `team`, not here. In `match_stat`, `stat_value` depends on the match, the player and the stat type together.

**3NF / BCNF.** In every FD above the determinant is a candidate key, so there are no transitive dependencies, and the tables are in BCNF (and therefore 3NF). Three design choices keep it that way:
- `manager_email` stays UNIQUE. Each entry has its own contact: the player for a singles entry, one partner for a pair, the manager for a squad. That makes it a candidate key. Without UNIQUE, `manager_email → manager_name` would be a transitive dependency.
- A venue's surface is an attribute of the venue, not of each match, so it isn't repeated in `match`. It's joined in when needed.
- The sport's rules (points, draws, duration) live once in `sport`. Matches and tournaments reach them through `tournament.sport_id`; they aren't copied into each match.

**Intentional, documented redundancy.** `tournament_team.played` and `points` can be derived from the completed matches and the sport's points rules. They are stored anyway, because every points-table read would otherwise have to aggregate all of a tournament's matches. The redundancy is controlled in three ways:
1. Only the AFTER trigger `trg_update_standings` writes them, once per match, when it becomes completed.
2. `CHECK (played = won + drawn + lost)` makes it impossible for them to disagree with each other.
3. A completed match can't be changed or deleted (`trg_a_lock_completed_match`), so the totals can't drift away from the matches.

### 5.4 Sample data

`sql/05_sample_data.sql` loads 6 disciplines, 6 venues, 29 entries, 108 players, 7 tournaments, 28 matches and their statistics. All of it is simulated. Every registration, fixture and result goes through the stored procedures, so loading the data already exercises every trigger. Dates are relative to `CURRENT_DATE`, so on any demo day there are completed results, upcoming fixtures and one tournament in each state:
- upcoming: the women's singles, with entries registered and no draw yet
- ongoing: the football league, basketball cup, men's singles knockout, doubles round robin and team championship
- completed: the cricket T20 cup

### 5.5 Evidence

The output of `sql/06_tests.sql` is below. It runs on a fresh build, and everything is rolled back afterwards. The full run gives **87 PASS, 0 FAIL**: 30 from section A (constraints and data), 35 from B (triggers, seeding and the draw) and 22 from C (procedures and views). Paste the result table from a fresh `setup` run here.
