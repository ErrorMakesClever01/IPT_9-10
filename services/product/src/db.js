// Connection pool to product_db. Settings come from docker-compose.yml / .env.
const { Pool } = require('pg');

const pool = new Pool({
  host: process.env.DB_HOST || 'localhost',
  port: Number(process.env.DB_PORT) || 5432,
  database: process.env.DB_NAME || 'product_db',
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  max: 10,
  connectionTimeoutMillis: 3000,
});

pool.on('error', (err) => console.error('database pool error:', err.message));

module.exports = pool;
