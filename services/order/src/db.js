// Connection pool to the shared strata_db (the order service's own schema, order_svc, via its login's search_path).
// Settings come only from environment variables (DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD).
const { Pool } = require('pg');

const pool = new Pool({
  host: process.env.DB_HOST || 'localhost',
  port: Number(process.env.DB_PORT) || 5432,
  database: process.env.DB_NAME || 'strata_db',
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  max: 10,
  connectionTimeoutMillis: 3000,
});

pool.on('error', (err) => console.error('database pool error:', err.message));

module.exports = pool;
