// Routes owned by C (Ismail): S1 Role select, S2 Dashboard, S6 Tournaments, S9 Leaderboards.
// SQL for each: PROJECT_GUIDE.md section 4. Registration, withdrawal and
// completion go through the procedures, which hold the business rules.
const router = require('express').Router();
const { pool } = require('../db');

const blank = (v) => (v === '' || v === undefined ? null : v);

// ---------------------------------------------------------------- S1 Role select
router.get('/roles', async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT t.team_id, t.name, s.name AS discipline, t.manager_name
       FROM team t JOIN sport s ON s.sport_id = t.sport_id
       ORDER BY s.name, t.name`);
    res.json(rows);
  } catch (err) { next(err); }
});

// ---------------------------------------------------------------- S2 Dashboard
router.get('/dashboard', async (req, res, next) => {
  try {
    const [upcoming, recent, counts] = await Promise.all([
      pool.query('SELECT * FROM v_upcoming_fixtures ORDER BY match_datetime LIMIT 5'),
      pool.query(
        `SELECT m.match_id, m.tournament_id, t.name AS tournament, h.name AS home_entry, m.home_score,
                m.away_score, a.name AS away_entry, s.score_unit, m.umpire_name, m.match_datetime
         FROM match m
         JOIN tournament t ON t.tournament_id = m.tournament_id
         JOIN sport s      ON s.sport_id = t.sport_id
         JOIN team h       ON h.team_id = m.home_team_id
         JOIN team a       ON a.team_id = m.away_team_id
         WHERE m.status = 'completed'
         ORDER BY m.match_datetime DESC
         LIMIT 5`),
      pool.query(
        `SELECT (SELECT COUNT(*) FROM tournament WHERE status IN ('upcoming', 'ongoing'))::int AS active_tournaments,
                (SELECT COUNT(*) FROM team)::int AS entries,
                (SELECT COUNT(*) FROM player)::int AS players,
                (SELECT COUNT(*) FROM match WHERE status = 'completed')::int AS results`),
    ]);
    res.json({ upcoming: upcoming.rows, recent: recent.rows, counts: counts.rows[0] });
  } catch (err) { next(err); }
});

// ---------------------------------------------------------------- S6 Tournaments
router.get('/tournaments', async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT t.tournament_id, t.sport_id, t.name, s.name AS discipline, t.format, t.start_date, t.end_date,
              t.status, t.sponsorship_budget, t.prize_money, COUNT(tt.team_id)::int AS entries
       FROM tournament t
       JOIN sport s ON s.sport_id = t.sport_id
       LEFT JOIN tournament_team tt ON tt.tournament_id = t.tournament_id
       GROUP BY t.tournament_id, s.name
       ORDER BY t.start_date DESC`);
    res.json(rows);
  } catch (err) { next(err); }
});

router.post('/tournaments', async (req, res, next) => {
  const { sport_id, name, start_date, end_date, format, sponsorship_budget, prize_money } = req.body;
  try {
    const { rows } = await pool.query(
      `INSERT INTO tournament (sport_id, name, start_date, end_date, format, sponsorship_budget, prize_money)
       VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING tournament_id`,              // CHECK prize <= budget
      [blank(sport_id), name, blank(start_date), blank(end_date), format,
       blank(sponsorship_budget) ?? 0, blank(prize_money) ?? 0]);
    res.status(201).json(rows[0]);
  } catch (err) { next(err); }
});

// only before it starts: the format can't change once matches are played
router.put('/tournaments/:id', async (req, res, next) => {
  const { name, start_date, end_date, format, sponsorship_budget, prize_money } = req.body;
  try {
    const { rowCount } = await pool.query(
      `UPDATE tournament SET name = $2, start_date = $3, end_date = $4, format = $5,
                             sponsorship_budget = $6, prize_money = $7
       WHERE tournament_id = $1 AND status = 'upcoming'`,
      [req.params.id, name, blank(start_date), blank(end_date), format,
       blank(sponsorship_budget) ?? 0, blank(prize_money) ?? 0]);
    if (!rowCount) return res.status(400).json({ error: 'Only an upcoming tournament can be edited' });
    res.json({ ok: true });
  } catch (err) { next(err); }
});

router.post('/tournaments/:id/cancel', async (req, res, next) => {
  try {
    const { rowCount } = await pool.query(
      `UPDATE tournament SET status = 'cancelled'
       WHERE tournament_id = $1 AND status IN ('upcoming', 'ongoing')`, [req.params.id]);
    if (!rowCount) return res.status(400).json({ error: 'Only an upcoming or ongoing tournament can be cancelled' });
    res.json({ ok: true });
  } catch (err) { next(err); }
});

router.post('/tournaments/:id/complete', async (req, res, next) => {
  try {
    await pool.query('CALL sp_complete_tournament($1)', [req.params.id]);
    res.json({ ok: true });
  } catch (err) { next(err); }
});

router.delete('/tournaments/:id', async (req, res, next) => {
  try {
    await pool.query('DELETE FROM tournament WHERE tournament_id = $1', [req.params.id]);  // blocked by results
    res.json({ ok: true });
  } catch (err) { next(err); }
});

// detail: the tournament, its points table, its bracket and who could still register
router.get('/tournaments/:id', async (req, res, next) => {
  const id = req.params.id;
  try {
    const info = await pool.query(
      `SELECT t.*, s.name AS discipline, s.score_unit
       FROM tournament t JOIN sport s ON s.sport_id = t.sport_id WHERE t.tournament_id = $1`, [id]);
    if (!info.rows.length) return res.status(404).json({ error: 'No such tournament' });

    const [table, bracket, eligible] = await Promise.all([
      pool.query(
        `SELECT position, team_id, team, seed, played, won, drawn, lost, points
         FROM v_points_table WHERE tournament_id = $1 ORDER BY position, team`, [id]),
      pool.query(
        `SELECT m.round_no, m.match_id, h.name AS home_entry, th.seed AS home_seed, m.home_score,
                m.away_score, a.name AS away_entry, ta.seed AS away_seed, m.status, m.match_datetime, m.court_no
         FROM match m
         JOIN team h             ON h.team_id = m.home_team_id
         JOIN team a             ON a.team_id = m.away_team_id
         JOIN tournament_team th ON th.tournament_id = m.tournament_id AND th.team_id = m.home_team_id
         JOIN tournament_team ta ON ta.tournament_id = m.tournament_id AND ta.team_id = m.away_team_id
         WHERE m.tournament_id = $1 AND m.status <> 'cancelled'
         ORDER BY m.round_no, m.match_id`, [id]),
      pool.query(
        `SELECT tm.team_id, tm.name
         FROM team tm JOIN tournament t ON t.sport_id = tm.sport_id
         WHERE t.tournament_id = $1
           AND NOT EXISTS (SELECT 1 FROM tournament_team tt
                           WHERE tt.tournament_id = $1 AND tt.team_id = tm.team_id)
         ORDER BY tm.name`, [id]),
    ]);
    res.json({ ...info.rows[0], table: table.rows, bracket: bracket.rows, eligible: eligible.rows });
  } catch (err) { next(err); }
});

router.post('/tournaments/:id/register', async (req, res, next) => {
  try {
    await pool.query('CALL sp_register_team($1, $2)', [req.params.id, blank(req.body.team_id)]);
    res.status(201).json({ ok: true });
  } catch (err) { next(err); }
});

router.post('/tournaments/:id/withdraw', async (req, res, next) => {
  try {
    await pool.query('CALL sp_withdraw_team($1, $2)', [req.params.id, blank(req.body.team_id)]);
    res.json({ ok: true });
  } catch (err) { next(err); }
});

// ---------------------------------------------------------------- S9 Leaderboards
router.get('/tournaments/:id/stat-types', async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      'SELECT DISTINCT stat_type FROM v_top_performers WHERE tournament_id = $1 ORDER BY stat_type',
      [req.params.id]);
    res.json(rows.map((r) => r.stat_type));
  } catch (err) { next(err); }
});

router.get('/tournaments/:id/leaderboard', async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT RANK() OVER (ORDER BY total DESC)::int AS rank, player_id, player, team, total::int
       FROM v_top_performers
       WHERE tournament_id = $1 AND stat_type = $2
       ORDER BY total DESC, player
       LIMIT 10`,
      [req.params.id, req.query.stat]);
    res.json(rows);
  } catch (err) { next(err); }
});

module.exports = router;
