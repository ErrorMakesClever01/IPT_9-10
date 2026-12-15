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

// ---- Internal: used by the order service. Not reachable from the browser,
// because the gateway only forwards /api/... paths.

// Check items as a list of {productId, qty} with whole quantities from 1 to 99.
function readItems(body) {
  const items = Array.isArray(body && body.items) ? body.items : [];
  if (!items.length) return null;
  for (const it of items) {
    if (typeof it.productId !== 'string' || !Number.isInteger(it.qty) || it.qty < 1 || it.qty > 99) return null;
  }
  // Same order every time, so two orders never lock rows in opposite order.
  return [...items].sort((a, b) => a.productId.localeCompare(b.productId));
}

// POST /internal/stock/reserve {items:[{productId, qty}]} -> [{productId, name, price, qty}]
// Takes the stock for every item, or for none of them (one transaction).
app.post('/internal/stock/reserve', async (req, res, next) => {
  const items = readItems(req.body);
  if (!items) return res.status(400).json({ error: 'Invalid items' });
  const client = await db.connect();
  try {
    await client.query('BEGIN');
    const lines = [];
    for (const it of items) {
      const { rows } = await client.query(
        'UPDATE products SET stock = stock - $2 WHERE id = $1 AND stock >= $2 RETURNING id, name, price',
        [it.productId, it.qty],
      );
      if (!rows.length) {
        await client.query('ROLLBACK');
        const found = await client.query('SELECT name FROM products WHERE id = $1', [it.productId]);
        return found.rows.length
          ? res.status(409).json({ error: `Not enough stock for ${found.rows[0].name}` })
          : res.status(404).json({ error: `Product ${it.productId} not found` });
      }
      lines.push({ productId: rows[0].id, name: rows[0].name, price: Number(rows[0].price), qty: it.qty });
    }
    await client.query('COMMIT');
    res.json(lines);
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {});
    next(err);
  } finally {
    client.release();
  }
});

// POST /internal/stock/release {items:[{productId, qty}]}: give stock back
// (used when an order could not be saved after its stock was reserved).
app.post('/internal/stock/release', async (req, res, next) => {
  const items = readItems(req.body);
  if (!items) return res.status(400).json({ error: 'Invalid items' });
  try {
    for (const it of items) {
      await db.query('UPDATE products SET stock = stock + $2 WHERE id = $1', [it.productId, it.qty]);
    }
    res.json({ released: items.length });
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
