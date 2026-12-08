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
