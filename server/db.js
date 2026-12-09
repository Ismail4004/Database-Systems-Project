// One connection pool for the whole API. pg reads PGHOST, PGPORT, PGDATABASE,
// PGUSER and PGPASSWORD from server/.env.
const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '.env') });
const { Pool } = require('pg');

const pool = new Pool();

// Runs fn(client) inside BEGIN ... COMMIT on one connection; any error rolls
// everything back. Use it for multi-step writes, e.g. a result plus its stats (S8).
async function withTransaction(fn) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await fn(client);
    await client.query('COMMIT');
    return result;
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
  }
}

module.exports = { pool, withTransaction };
