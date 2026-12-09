// Routes owned by A (Omer): S3 Venues, S4 Entries, S5 Roster. SQL for each: PROJECT_GUIDE.md section 4.
// Every query is parameterized. Business rules (roster limit, FK RESTRICT on
// delete, CHECKs) are enforced by the database; its message goes to the screen.
const router = require('express').Router();
const { pool } = require('../db');

const blank = (v) => (v === '' || v === undefined ? null : v);   // empty form field -> NULL

// ---------------------------------------------------------------- S3 Venues
router.get('/venues', async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT v.venue_id, v.name, v.city, v.capacity, v.courts, v.surface,
              (SELECT COUNT(*)::int FROM match m WHERE m.venue_id = v.venue_id) AS matches
       FROM venue v ORDER BY v.city, v.name`);
    res.json(rows);
  } catch (err) { next(err); }
});

router.post('/venues', async (req, res, next) => {
  const { name, city, capacity, courts, surface } = req.body;
  try {
    const { rows } = await pool.query(
      `INSERT INTO venue (name, city, capacity, courts, surface)
       VALUES ($1, $2, $3, $4, $5) RETURNING venue_id`,
      [name, city, blank(capacity), blank(courts) ?? 1, blank(surface)]);
    res.status(201).json(rows[0]);
  } catch (err) { next(err); }
});

router.put('/venues/:id', async (req, res, next) => {
  const { name, city, capacity, courts, surface } = req.body;
  try {
    await pool.query(
      `UPDATE venue SET name = $2, city = $3, capacity = $4, courts = $5, surface = $6
       WHERE venue_id = $1`,
      [req.params.id, name, city, blank(capacity), blank(courts), blank(surface)]);
    res.json({ ok: true });
  } catch (err) { next(err); }
});

router.delete('/venues/:id', async (req, res, next) => {
  try {
    await pool.query('DELETE FROM venue WHERE venue_id = $1', [req.params.id]);   // FK RESTRICT if used
    res.json({ ok: true });
  } catch (err) { next(err); }
});

// ---------------------------------------------------------------- S4 Entries
router.get('/entries', async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT t.team_id, t.sport_id, t.name, t.city, s.name AS discipline, t.manager_name, t.manager_email,
              (SELECT COUNT(*)::int FROM player p WHERE p.team_id = t.team_id) AS players, s.max_roster
       FROM team t JOIN sport s ON s.sport_id = t.sport_id
       ORDER BY s.name, t.name`);
    res.json(rows);
  } catch (err) { next(err); }
});

router.post('/entries', async (req, res, next) => {
  const { sport_id, name, city, manager_name, manager_email } = req.body;
  try {
    const { rows } = await pool.query(
      `INSERT INTO team (sport_id, name, city, manager_name, manager_email)
       VALUES ($1, $2, $3, $4, $5) RETURNING team_id`,
      [blank(sport_id), name, city, manager_name, manager_email]);
    res.status(201).json(rows[0]);
  } catch (err) { next(err); }
});

// sport_id is deliberately not updatable: the entry's players and matches belong to that discipline
router.put('/entries/:id', async (req, res, next) => {
  const { name, city, manager_name, manager_email } = req.body;
  try {
    await pool.query(
      `UPDATE team SET name = $2, city = $3, manager_name = $4, manager_email = $5 WHERE team_id = $1`,
      [req.params.id, name, city, manager_name, manager_email]);
    res.json({ ok: true });
  } catch (err) { next(err); }
});

router.delete('/entries/:id', async (req, res, next) => {
  try {
    await pool.query('DELETE FROM team WHERE team_id = $1', [req.params.id]);   // FK RESTRICT once it has matches
    res.json({ ok: true });
  } catch (err) { next(err); }
});

// ---------------------------------------------------------------- S5 Roster
router.get('/entries/:id/players', async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT player_id, jersey_no, name, position, ranking, dob,
              date_part('year', age(dob))::int AS age
       FROM player WHERE team_id = $1 ORDER BY ranking NULLS LAST, name`,
      [req.params.id]);
    res.json(rows);
  } catch (err) { next(err); }
});

router.post('/entries/:id/players', async (req, res, next) => {
  const { name, dob, position, jersey_no, ranking } = req.body;
  try {
    const { rows } = await pool.query(
      `INSERT INTO player (team_id, name, dob, position, jersey_no, ranking)
       VALUES ($1, $2, $3, $4, $5, $6) RETURNING player_id`,                   // trg_roster_limit
      [req.params.id, name, blank(dob), blank(position), blank(jersey_no), blank(ranking)]);
    res.status(201).json(rows[0]);
  } catch (err) { next(err); }
});

router.put('/players/:id', async (req, res, next) => {
  const { name, dob, position, jersey_no, ranking } = req.body;
  try {
    await pool.query(
      `UPDATE player SET name = $2, dob = $3, position = $4, jersey_no = $5, ranking = $6
       WHERE player_id = $1`,
      [req.params.id, name, blank(dob), blank(position), blank(jersey_no), blank(ranking)]);
    res.json({ ok: true });
  } catch (err) { next(err); }
});

router.delete('/players/:id', async (req, res, next) => {
  try {
    await pool.query('DELETE FROM player WHERE player_id = $1', [req.params.id]);   // RESTRICT if they have stats
    res.json({ ok: true });
  } catch (err) { next(err); }
});

module.exports = router;
