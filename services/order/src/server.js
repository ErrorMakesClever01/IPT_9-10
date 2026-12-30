// STRATA order service: places orders and lists them, in its own schema (order_svc) of the shared strata_db.
// It checks the user with the user service and takes stock from the product service.
// Their addresses come from USER_SERVICE_URL and PRODUCT_SERVICE_URL (Kubernetes: user.user.svc.cluster.local:3001,
// product.product.svc.cluster.local:3002); the defaults are the Docker Compose names.
// SOURCE: taken from the branch solution/full-app (not written by the order owner). See order-working/README.md.
const crypto = require('crypto');
const express = require('express');
const db = require('./db');

const app = express();
app.use(express.json({ limit: '20kb' }));

const PORT = Number(process.env.PORT) || 3003;
const SERVICE = 'order';
const USER_SERVICE_URL = process.env.USER_SERVICE_URL || 'http://user:3001';
const PRODUCT_SERVICE_URL = process.env.PRODUCT_SERVICE_URL || 'http://product:3002';

const clean = (v, max = 200) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
const badRequest = (res, error) => res.status(400).json({ error });

// Call another service. Returns {status, data}; network problems throw.
async function callService(url, options = {}) {
  const res = await fetch(url, {
    ...options,
    headers: { 'Content-Type': 'application/json' },
    body: options.body ? JSON.stringify(options.body) : undefined,
    signal: AbortSignal.timeout(5000),
  });
  const data = (res.headers.get('content-type') || '').includes('json') ? await res.json() : null;
  return { status: res.status, data };
}

// e.g. ST-7K2QXA
const newOrderId = () => 'ST-' + crypto.randomBytes(6).toString('base64url').replace(/[^A-Za-z0-9]/g, '').slice(0, 6).toUpperCase().padEnd(6, 'X');

// Database rows -> the shape the website expects.
function toOrder(row, items) {
  return {
    id: row.id,
    userId: Number(row.user_id),
    items: items.map((i) => ({ productId: i.product_id, name: i.name, qty: i.qty, price: Number(i.price) })),
    status: row.status,
    total: Number(row.total),
    shipping: { name: row.ship_name, address: row.ship_address, city: row.ship_city },
    createdAt: row.created_at,
  };
}

app.get('/health', async (req, res) => {
  try {
    await db.query('SELECT 1');
    res.json({ service: SERVICE, status: 'ok', db: 'ok' });
  } catch (err) {
    res.status(503).json({ service: SERVICE, status: 'error', db: err.message });
  }
});

// POST /api/orders {userId, items:[{productId, qty}], shipping:{name, address, city}} -> Order
app.post('/api/orders', async (req, res, next) => {
  try {
    const userId = Number(req.body.userId);
    const items = Array.isArray(req.body.items) ? req.body.items : [];
    const shipping = req.body.shipping || {};
    const ship = { name: clean(shipping.name, 100), address: clean(shipping.address), city: clean(shipping.city, 100) };

    if (!Number.isInteger(userId) || userId < 1) return badRequest(res, 'Please log in again.');
    if (!items.length || items.length > 20) return badRequest(res, 'Your bag is empty.');
    if (!ship.name || !ship.address || !ship.city) return badRequest(res, 'Fill in every field marked *.');

    // 1. Does this user exist? (user service)
    const user = await callService(`${USER_SERVICE_URL}/internal/users/${userId}`);
    if (user.status === 404) return badRequest(res, 'Please log in again.');
    if (user.status !== 200) throw new Error(`user service answered ${user.status}`);

    // 2. Take the stock, all or nothing (product service). It also gives the current names and prices.
    const wanted = items.map((i) => ({ productId: String(i.productId), qty: Number(i.qty) }));
    const stock = await callService(`${PRODUCT_SERVICE_URL}/internal/stock/reserve`, { method: 'POST', body: { items: wanted } });
    if ([400, 404, 409].includes(stock.status)) return res.status(stock.status === 404 ? 400 : stock.status).json(stock.data);
    if (stock.status !== 200) throw new Error(`product service answered ${stock.status}`);
    const lines = stock.data;
    const total = Math.round(lines.reduce((s, l) => s + l.price * l.qty, 0) * 100) / 100;

    // 3. Save the order and its lines in one transaction (strata_db, schema order_svc).
    const client = await db.connect();
    try {
      await client.query('BEGIN');
      const id = newOrderId();
      const { rows } = await client.query(
        `INSERT INTO orders (id, user_id, total, ship_name, ship_address, ship_city)
         VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
        [id, userId, total, ship.name, ship.address, ship.city],
      );
      const saved = [];
      for (const l of lines) {
        const r = await client.query(
          'INSERT INTO order_items (order_id, product_id, name, price, qty) VALUES ($1, $2, $3, $4, $5) RETURNING *',
          [id, l.productId, l.name, l.price, l.qty],
        );
        saved.push(r.rows[0]);
      }
      await client.query('COMMIT');
      res.status(201).json(toOrder(rows[0], saved));
    } catch (err) {
      await client.query('ROLLBACK').catch(() => {});
      // The order wasn't saved, so give the stock back.
      await callService(`${PRODUCT_SERVICE_URL}/internal/stock/release`, { method: 'POST', body: { items: wanted } })
        .catch((e) => console.error('stock release failed:', e.message));
      throw err;
    } finally {
      client.release();
    }
  } catch (err) { next(err); }
});

// GET /api/orders?userId=1 -> Order[] (newest first)
app.get('/api/orders', async (req, res, next) => {
  try {
    if (!/^\d+$/.test(String(req.query.userId || ''))) return badRequest(res, 'userId is required');
    const { rows: orders } = await db.query(
      'SELECT * FROM orders WHERE user_id = $1 ORDER BY created_at DESC LIMIT 100', [req.query.userId]);
    if (!orders.length) return res.json([]);
    const { rows: items } = await db.query(
      'SELECT * FROM order_items WHERE order_id = ANY($1) ORDER BY id', [orders.map((o) => o.id)]);
    res.json(orders.map((o) => toOrder(o, items.filter((i) => i.order_id === o.id))));
  } catch (err) { next(err); }
});

app.use((req, res) => res.status(404).json({ error: 'Not found', path: req.path }));

// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  if (err.type === 'entity.parse.failed') return badRequest(res, 'Invalid JSON');
  console.error(err);
  res.status(500).type('text').send('internal error');
});

const server = app.listen(PORT, () => console.log(`${SERVICE} service listening on ${PORT}`));

for (const sig of ['SIGTERM', 'SIGINT']) {
  process.on(sig, () => server.close(() => db.end().then(() => process.exit(0))));
}
