// STRATA order service. YOUR TASK: connect it to the shared strata_db (see ../README.md, "Student guide").
// Until a route is built it answers 501 in plain text, so the website keeps using its demo data.
const express = require('express');
// TODO 1: create src/db.js with a pg Pool that reads DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD,
//         then load it here:  const db = require('./db');

const app = express();
app.use(express.json());

const PORT = Number(process.env.PORT) || 3003;
const SERVICE = 'order';
const todo = (res, what) => res.status(501).type('text').send(`${SERVICE} service: TODO ${what}`);

// TODO 2: run "SELECT 1" against the database here and answer 503 if it fails.
app.get('/health', (req, res) => res.json({ service: SERVICE, status: 'ok', db: 'not connected yet' }));
// The other services, reached by their Docker Compose names.
const USER_SERVICE_URL = process.env.USER_SERVICE_URL || 'http://user:3001';
const PRODUCT_SERVICE_URL = process.env.PRODUCT_SERVICE_URL || 'http://product:3002';

// TODO 3: POST /api/orders {userId, items:[{productId, qty}], shipping:{name, address, city}}
//   a) fetch(`${USER_SERVICE_URL}/internal/users/${userId}`)  -> 404 means "Please log in again." (400)
//   b) fetch(`${PRODUCT_SERVICE_URL}/internal/stock/reserve`, POST items) -> 409 means not enough stock
//   c) in ONE transaction: INSERT the order (id like "ST-7K2QXA", total = sum of price * qty)
//      and one order_items row per line. If it fails, ROLLBACK and call /internal/stock/release.
//   d) answer 201 {id, userId, items:[{productId, name, qty, price}], status, total, shipping, createdAt}
app.post('/api/orders', (req, res) => todo(res, 'place an order'));

// TODO 4: GET /api/orders?userId=1 -> that user's orders, newest first, each with its items.
app.get('/api/orders', (req, res) => todo(res, 'list orders'));

app.use((req, res) => res.status(404).json({ error: "Not found", path: req.path }));

const server = app.listen(PORT, () => console.log(`${SERVICE} service listening on ${PORT}`));

// Let docker stop the container cleanly.
for (const sig of ["SIGTERM", "SIGINT"]) {
  process.on(sig, () => server.close(() => process.exit(0)));
}
