// STRATA product service. YOUR TASK: connect it to the shared strata_db (see ../README.md, "Student guide").
// Until a route is built it answers 501 in plain text, so the website keeps using its demo data.
const express = require('express');
const db = require('./db'); // pg Pool to strata_db, configured from DB_* environment variables

const app = express();
app.use(express.json());

const PORT = Number(process.env.PORT) || 3002;
const SERVICE = 'product';
const todo = (res, what) => res.status(501).type('text').send(`${SERVICE} service: TODO ${what}`);

// Health: 200 when the database answers SELECT 1, 503 when it can't be reached.
app.get('/health', async (req, res) => {
  try {
    await db.query('SELECT 1');
    res.json({ service: SERVICE, status: 'ok', db: 'ok' });
  } catch (err) {
    console.error('health check: database unreachable:', err.message);
    res.status(503).json({ service: SERVICE, status: 'error', db: 'down' });
  }
});

// TODO 3: GET /api/products -> every row of the products table as JSON (newest year first).
//         Optional ?category=dive filter. Tip: Postgres returns numeric as a string, convert price with Number().
app.get('/api/products', (req, res) => todo(res, 'list products'));

// TODO 4: GET /api/products/:id -> one product, or 404 {"error":"Product not found"}.
//         Use a parameter ($1), never put user input straight into SQL.
app.get('/api/products/:id', (req, res) => todo(res, 'get one product'));

// TODO 5 (needed by the order service): POST /internal/stock/reserve {items:[{productId, qty}]}
//         In ONE transaction, for each item: UPDATE products SET stock = stock - qty WHERE id = ... AND stock >= qty.
//         If any item fails: ROLLBACK and answer 409 {"error":"Not enough stock for <name>"}.
//         On success answer [{productId, name, price, qty}].
//         POST /internal/stock/release gives stock back (used if saving the order fails).
app.post('/internal/stock/reserve', (req, res) => todo(res, 'reserve stock'));
app.post('/internal/stock/release', (req, res) => todo(res, 'release stock'));

app.use((req, res) => res.status(404).json({ error: "Not found", path: req.path }));

// Start listening only when run directly (node src/server.js), not when a test imports the app.
if (require.main === module) {
  const server = app.listen(PORT, () => console.log(`${SERVICE} service listening on ${PORT}`));

  // Let docker stop the container cleanly.
  for (const sig of ["SIGTERM", "SIGINT"]) {
    process.on(sig, () => server.close(() => db.end().finally(() => process.exit(0))));
  }
}

module.exports = app;
