// Shared, read-only endpoints every screen can use.
const router = require('express').Router();
const { pool } = require('../db');

router.get('/health', async (req, res, next) => {
  try {
    const { rows } = await pool.query('SELECT current_database() AS db, now() AS time');
    res.json({ ok: true, ...rows[0] });
  } catch (err) { next(err); }
});

// Everything the dropdowns need, in one call
router.get('/lookups', async (req, res, next) => {
  try {
    const [sports, venues, teams, tournaments] = await Promise.all([
      pool.query('SELECT sport_id, name, max_roster, allows_draw, score_unit FROM sport ORDER BY name'),
      pool.query('SELECT venue_id, name, city, courts, surface FROM venue ORDER BY name'),
      pool.query(`SELECT t.team_id, t.name, t.sport_id, s.name AS sport
                  FROM team t JOIN sport s ON s.sport_id = t.sport_id ORDER BY s.name, t.name`),
      pool.query(`SELECT tournament_id, name, sport_id, status, format, start_date, end_date
                  FROM tournament ORDER BY start_date DESC`),
    ]);
    res.json({
      sports: sports.rows, venues: venues.rows, teams: teams.rows, tournaments: tournaments.rows,
    });
  } catch (err) { next(err); }
});

module.exports = router;
