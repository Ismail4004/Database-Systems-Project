// Express API. Every query is parameterized ($1, $2 ...); never build SQL by
// concatenating user input. Procedures are run with CALL.
const express = require('express');
const { pool } = require('./db');

const app = express();
app.use(express.json());

// Shared endpoints (health check, dropdown data)
app.use('/api', require('./routes/common'));

// One routes file per owner, so nobody edits the same file
app.use('/api', require('./routes/a'));   // A: venues, entries, roster      (S3-S5)
app.use('/api', require('./routes/b'));   // B: fixtures, draw, results     (S7-S8)
app.use('/api', require('./routes/c'));   // C: dashboard, tournaments, leaderboards (S1, S2, S6, S9)

app.use('/api', (req, res) => res.status(404).json({ error: 'No such API route' }));

// Errors. A message raised by a trigger or procedure (RAISE EXCEPTION) or a
// broken constraint goes back to the screen unchanged: that's how the
// database's business rules show up in the UI.
app.use((err, req, res, next) => {
  if (err.code) {                                   // an error from PostgreSQL
    return res.status(400).json({ error: err.message, detail: err.detail, code: err.code });
  }
  console.error(err);
  res.status(500).json({ error: 'Server error: ' + err.message });
});

const port = process.env.PORT || 3001;
app.listen(port, async () => {
  try {
    const { rows } = await pool.query('SELECT current_database() AS db');
    console.log(`API on http://localhost:${port}, connected to ${rows[0].db}`);
  } catch (err) {
    console.error(`API on http://localhost:${port}, but the database connection FAILED: ${err.message}`);
    console.error('Check server/.env, and run setup.bat / setup.sh to build tournament_db.');
  }
});
