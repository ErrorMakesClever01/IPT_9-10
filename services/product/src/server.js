// STRATA product service: the watch catalogue, stored in product_db.
const express = require('express');
const db = require('./db');

const app = express();
app.use(express.json());

const PORT = Number(process.env.PORT) || 3002;
const SERVICE = 'product';

const COLUMNS = 'id, name, category, price, size, stock, year, movement, water, tagline, notes, img';

// Postgres returns numeric as a string ("640.00"); the website wants a number.
const toProduct = (row) => ({ ...row, price: Number(row.price) });

// Health: is the service up, and can it reach its database?
app.get('/health', async (req, res) => {
  try {
    await db.query('SELECT 1');
    res.json({ service: SERVICE, status: 'ok', db: 'ok' });
  } catch (err) {
    res.status(503).json({ service: SERVICE, status: 'error', db: err.message });
  }
});

// GET /api/products  (optional ?category=dive)
app.get('/api/products', async (req, res, next) => {
  try {
    const { category } = req.query;
    const { rows } = category
      ? await db.query(`SELECT ${COLUMNS} FROM products WHERE category = $1 ORDER BY year DESC, name`, [category])
      : await db.query(`SELECT ${COLUMNS} FROM products ORDER BY year DESC, name`);
    res.json(rows.map(toProduct));
  } catch (err) { next(err); }
});

// GET /api/products/:id
app.get('/api/products/:id', async (req, res, next) => {
  try {
    const { rows } = await db.query(`SELECT ${COLUMNS} FROM products WHERE id = $1`, [req.params.id]);
    if (!rows.length) return res.status(404).json({ error: 'Product not found' });
    res.json(toProduct(rows[0]));
  } catch (err) { next(err); }
});

app.use((req, res) => res.status(404).json({ error: 'Not found', path: req.path }));

// Database or code errors: log them, and answer with plain text so the website
// treats it as "backend unavailable" and falls back to its demo data.
// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  console.error(err);
  res.status(500).type('text').send('internal error');
});

const server = app.listen(PORT, () => console.log(`${SERVICE} service listening on ${PORT}`));

// Let docker stop the container cleanly.
for (const sig of ['SIGTERM', 'SIGINT']) {
  process.on(sig, () => server.close(() => db.end().then(() => process.exit(0))));
}
