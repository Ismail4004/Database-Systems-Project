// Routes owned by C (Ismail): S1 Role select, S2 Dashboard, S6 Tournaments, S9 Leaderboards. SQL for each: PROJECT_GUIDE.md section 4.
//
// Pattern:
//   router.post('/tournaments/:id/draw', async (req, res, next) => {
//     try {
//       await pool.query('CALL sp_make_knockout_draw($1, $2, $3)', [req.params.id, req.body.venueId, req.body.start]);
//       res.status(201).json({ ok: true });
//     } catch (err) { next(err); }      // the database's own message reaches the screen
//   });
// For several writes that must succeed together, use withTransaction(async (client) => { ... }).
const router = require('express').Router();
const { pool, withTransaction } = require('../db');

module.exports = router;
