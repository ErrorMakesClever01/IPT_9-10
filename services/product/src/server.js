// STRATA product service. YOUR TASK: connect it to the shared strata_db (see ../README.md, "Student guide").
// Until a route is built it answers 501 in plain text, so the website keeps using its demo data.
const express = require('express');
const client = require('prom-client'); // Prometheus metrics for GET /metrics
const db = require('./db'); // pg Pool to strata_db, configured from DB_* environment variables

const app = express();
app.use(express.json());

// ---- Prometheus metrics ----
// Default Node.js metrics (CPU, memory, event loop lag, GC) plus a request counter and a latency histogram.
const register = new client.Registry();
register.setDefaultLabels({ service: 'product' });
client.collectDefaultMetrics({ register });
const httpRequests = new client.Counter({
  name: 'http_requests_total',
  help: 'Total HTTP requests',
  labelNames: ['method', 'route', 'status'],
  registers: [register],
});
const httpDuration = new client.Histogram({
  name: 'http_request_duration_seconds',
  help: 'HTTP request duration in seconds',
  labelNames: ['method', 'route', 'status'],
  buckets: [0.01, 0.05, 0.1, 0.3, 0.5, 1, 2, 5],
  registers: [register],
});
// Label by the route pattern (/api/products/:id), not the raw URL, so ids don't create endless label values.
app.use((req, res, next) => {
  const end = httpDuration.startTimer();
  res.on('finish', () => {
    const route = req.route ? req.baseUrl + req.route.path : 'unmatched';
    const labels = { method: req.method, route, status: res.statusCode };
    httpRequests.inc(labels);
    end(labels);
  });
  next();
});
app.get('/metrics', async (req, res) => {
  res.set('Content-Type', register.contentType);
  res.end(await register.metrics());
});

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

// Columns sent to the website. We list them instead of SELECT * so created_at / updated_at stay internal.
// "products" has no schema prefix: the product_svc login has search_path = product_svc (set in
// db/init/01-app-users.sh), so Postgres finds the table in the service's own schema of strata_db.
const PRODUCT_COLUMNS = 'id, name, category, price, size, stock, year, movement, water, tagline, notes, img';

// The five values allowed by the CHECK constraint in db/init/products.sql.
const CATEGORIES = ['dive', 'chrono', 'dress', 'field', 'limited'];

// pg returns numeric(10,2) as a string ("640.00") so it never loses precision.
// The website sorts and adds prices, so turn it into a real number (640).
const toProduct = (row) => ({ ...row, price: Number(row.price) });

// TODO 3 (done): GET /api/products -> every product, newest year first. Optional ?category=dive filter.
app.get('/api/products', async (req, res) => {
  const { category } = req.query;

  // Reject a category the table can never contain, so a typo gives a clear 400 instead of a silent [].
  if (category !== undefined && !CATEGORIES.includes(category)) {
    return res.status(400).json({ error: 'Unknown category' });
  }

  // $1 is a placeholder: pg sends the value separately from the SQL text, so user input can never
  // change the query (no SQL injection). We only add the WHERE clause when a category was given.
  // "year DESC NULLS LAST" = newest first, rows without a year at the end; "name" breaks ties so the order is stable.
  const sql = category
    ? `SELECT ${PRODUCT_COLUMNS} FROM products WHERE category = $1 ORDER BY year DESC NULLS LAST, name`
    : `SELECT ${PRODUCT_COLUMNS} FROM products ORDER BY year DESC NULLS LAST, name`;
  const params = category ? [category] : [];

  // An async route must catch its own errors, otherwise a DB failure leaves the request hanging.
  try {
    const { rows } = await db.query(sql, params);
    res.json(rows.map(toProduct));
  } catch (err) {
    console.error('list products failed:', err.message);
    res.status(500).json({ error: 'Internal error' });
  }
});

// TODO 4 (done): GET /api/products/:id -> one product, or 404 {"error":"Product not found"}.
app.get('/api/products/:id', async (req, res) => {
  try {
    // req.params.id goes in as parameter $1, never pasted into the SQL string.
    const { rows } = await db.query(`SELECT ${PRODUCT_COLUMNS} FROM products WHERE id = $1`, [req.params.id]);

    // No row means the id does not exist. The website shows data.error, so keep this exact text.
    if (rows.length === 0) {
      return res.status(404).json({ error: 'Product not found' });
    }
    res.json(toProduct(rows[0]));
  } catch (err) {
    console.error('get product failed:', err.message);
    res.status(500).json({ error: 'Internal error' });
  }
});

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
