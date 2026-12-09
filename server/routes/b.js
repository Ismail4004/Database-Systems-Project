// Routes owned by B (Junaid): S7 Fixtures and draw, S8 Record result. SQL for each: PROJECT_GUIDE.md section 4.
// Scheduling rules (court clash, one match a day, rest period, knockout rules)
// live in trg_validate_match; this file only passes the request on.
const router = require('express').Router();
const { pool, withTransaction } = require('../db');

const blank = (v) => (v === '' || v === undefined ? null : v);

// ---------------------------------------------------------------- S7 Fixtures and draw
router.get('/tournaments/:id/matches', async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT m.match_id, m.round_no, m.match_datetime, m.home_team_id, h.name AS home_entry,
              m.away_team_id, a.name AS away_entry, m.venue_id, v.name AS venue, m.court_no, v.surface,
              m.status, m.home_score, m.away_score, m.umpire_name
       FROM match m
       JOIN team h  ON h.team_id = m.home_team_id
       JOIN team a  ON a.team_id = m.away_team_id
       JOIN venue v ON v.venue_id = m.venue_id
       WHERE m.tournament_id = $1
       ORDER BY m.round_no, m.match_datetime`,
      [req.params.id]);
    res.json(rows);
  } catch (err) { next(err); }
});

// registered entries, best seed first (for the home/away dropdowns)
router.get('/tournaments/:id/entrants', async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT tm.team_id, tm.name, tt.seed
       FROM tournament_team tt JOIN team tm ON tm.team_id = tt.team_id
       WHERE tt.tournament_id = $1
       ORDER BY tt.seed NULLS LAST, tm.name`,
      [req.params.id]);
    res.json(rows);
  } catch (err) { next(err); }
});

router.post('/tournaments/:id/seed', async (req, res, next) => {
  try {
    await pool.query('CALL sp_seed_entries($1)', [req.params.id]);
    res.json({ ok: true });
  } catch (err) { next(err); }
});

router.post('/tournaments/:id/draw', async (req, res, next) => {
  const { venue_id, start } = req.body;
  try {
    await pool.query('CALL sp_make_knockout_draw($1, $2, $3)', [req.params.id, blank(venue_id), blank(start)]);
    res.status(201).json({ ok: true });
  } catch (err) { next(err); }
});

router.post('/tournaments/:id/matches', async (req, res, next) => {
  const { venue_id, home, away, datetime, court_no, round_no } = req.body;
  try {
    await pool.query('CALL sp_schedule_match($1, $2, $3, $4, $5, $6, $7)',
      [req.params.id, blank(venue_id), blank(home), blank(away), blank(datetime),
       blank(court_no) ?? 1, blank(round_no) ?? 1]);
    res.status(201).json({ ok: true });
  } catch (err) { next(err); }
});

// reschedule: the trigger re-checks clashes and rest periods
router.put('/matches/:id', async (req, res, next) => {
  const { match_datetime, venue_id, court_no } = req.body;
  try {
    await pool.query(
      'UPDATE match SET match_datetime = $2, venue_id = $3, court_no = $4 WHERE match_id = $1',
      [req.params.id, blank(match_datetime), blank(venue_id), blank(court_no)]);
    res.json({ ok: true });
  } catch (err) { next(err); }
});

router.post('/matches/:id/cancel', async (req, res, next) => {
  try {
    await pool.query("UPDATE match SET status = 'cancelled' WHERE match_id = $1", [req.params.id]);  // locked if completed
    res.json({ ok: true });
  } catch (err) { next(err); }
});

// "Which courts are free at this time?" (venue, start time, and the tournament
// whose sport gives the length of the new match)
router.get('/venues/:id/free-courts', async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT c.court_no
       FROM venue v
       CROSS JOIN LATERAL generate_series(1, v.courts) AS c(court_no)
       WHERE v.venue_id = $1
         AND NOT EXISTS (
             SELECT 1
             FROM match m
             JOIN tournament t ON t.tournament_id = m.tournament_id
             JOIN sport s      ON s.sport_id = t.sport_id
             WHERE m.venue_id = v.venue_id AND m.court_no = c.court_no AND m.status <> 'cancelled'
               AND m.match_datetime < $2::timestamp + make_interval(mins => (
                     SELECT s2.match_duration_minutes FROM tournament t2
                     JOIN sport s2 ON s2.sport_id = t2.sport_id WHERE t2.tournament_id = $3))
               AND $2::timestamp < m.match_datetime + make_interval(mins => s.match_duration_minutes))
       ORDER BY c.court_no`,
      [req.params.id, req.query.start, req.query.tournament]);
    res.json(rows.map((r) => r.court_no));
  } catch (err) { next(err); }
});

// ---------------------------------------------------------------- S8 Record result and stats
// One match with everything the result form needs: the match, its sport's
// rules, the players of both entries and any stats already recorded.
router.get('/matches/:id', async (req, res, next) => {
  try {
    const match = await pool.query(
      `SELECT m.match_id, m.tournament_id, t.name AS tournament, t.format, m.round_no, m.match_datetime,
              h.name AS home_entry, a.name AS away_entry, m.status, m.home_score, m.away_score, m.umpire_name,
              s.name AS sport, s.score_unit, s.allows_draw, v.name AS venue, m.court_no
       FROM match m
       JOIN tournament t ON t.tournament_id = m.tournament_id
       JOIN sport s      ON s.sport_id = t.sport_id
       JOIN team h       ON h.team_id = m.home_team_id
       JOIN team a       ON a.team_id = m.away_team_id
       JOIN venue v      ON v.venue_id = m.venue_id
       WHERE m.match_id = $1`,
      [req.params.id]);
    if (!match.rows.length) return res.status(404).json({ error: 'No such match' });

    const [players, stats] = await Promise.all([
      pool.query(
        `SELECT p.player_id, p.name, p.jersey_no, tm.name AS entry
         FROM match m
         JOIN player p ON p.team_id IN (m.home_team_id, m.away_team_id)
         JOIN team tm  ON tm.team_id = p.team_id
         WHERE m.match_id = $1
         ORDER BY tm.name, p.name`,
        [req.params.id]),
      pool.query(
        `SELECT ms.player_id, p.name AS player, ms.stat_type, ms.stat_value
         FROM match_stat ms JOIN player p ON p.player_id = ms.player_id
         WHERE ms.match_id = $1
         ORDER BY ms.stat_type, ms.stat_value DESC`,
        [req.params.id]),
    ]);
    res.json({ ...match.rows[0], players: players.rows, stats: stats.rows });
  } catch (err) { next(err); }
});

// The result and its stats are saved as ONE transaction: if any stat row is
// rejected (wrong player, bad value) the result is rolled back too.
router.post('/matches/:id/result', async (req, res, next) => {
  const { home_score, away_score, umpire, stats = [] } = req.body;
  try {
    await withTransaction(async (client) => {
      await client.query('CALL sp_record_result($1, $2, $3, $4)',
        [req.params.id, blank(home_score), blank(away_score), blank(umpire)]);
      for (const s of stats) {
        await client.query(
          'INSERT INTO match_stat (match_id, player_id, stat_type, stat_value) VALUES ($1, $2, $3, $4)',
          [req.params.id, blank(s.player_id), blank(s.stat_type), blank(s.stat_value)]);
      }
    });
    res.json({ ok: true });
  } catch (err) { next(err); }
});

// stats on an already completed match: add, correct, delete
router.post('/matches/:id/stats', async (req, res, next) => {
  const { player_id, stat_type, stat_value } = req.body;
  try {
    await pool.query(
      'INSERT INTO match_stat (match_id, player_id, stat_type, stat_value) VALUES ($1, $2, $3, $4)',
      [req.params.id, blank(player_id), blank(stat_type), blank(stat_value)]);
    res.status(201).json({ ok: true });
  } catch (err) { next(err); }
});

router.put('/matches/:id/stats/:player/:type', async (req, res, next) => {
  try {
    await pool.query(
      'UPDATE match_stat SET stat_value = $4 WHERE match_id = $1 AND player_id = $2 AND stat_type = $3',
      [req.params.id, req.params.player, req.params.type, blank(req.body.stat_value)]);
    res.json({ ok: true });
  } catch (err) { next(err); }
});

router.delete('/matches/:id/stats/:player/:type', async (req, res, next) => {
  try {
    await pool.query(
      'DELETE FROM match_stat WHERE match_id = $1 AND player_id = $2 AND stat_type = $3',
      [req.params.id, req.params.player, req.params.type]);
    res.json({ ok: true });
  } catch (err) { next(err); }
});

module.exports = router;
