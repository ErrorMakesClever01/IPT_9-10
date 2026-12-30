/// Connection pool to the shared strata_db (the product service's own schema). Settings come only from environment variables,
// which docker-compose.yml fills in from .env (never hard-code a password here).
const { Pool } = require('pg');

const pool = new Pool({
  host: process.env.DB_HOST || 'localhost',
  port: Number(process.env.DB_PORT) || 5432,
  database: process.env.DB_NAME || 'strata_db',
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  max: 10,
  // Fail fast if the database is unreachable, so /health answers before Docker's 3 s healthcheck timeout.
  connectionTimeoutMillis: 2000,
});

// An idle connection that drops (e.g. the database restarts) must not crash the service.
pool.on('error', (err) => console.error('strata_db pool error:', err.message));

module.exports = pool;
