// STRATA user service: sign up and log in, stored in user_db.
const express = require('express');
const bcrypt = require('bcryptjs');
const db = require('./db');

const app = express();
app.use(express.json({ limit: '10kb' }));

const PORT = Number(process.env.PORT) || 3001;
const SERVICE = 'user';
const BCRYPT_ROUNDS = 10;

// What we send back about a user: never the password hash.
const PUBLIC_COLUMNS = 'id, name, email, address, city';
const toUser = (row) => ({ ...row, id: Number(row.id) });

const clean = (v, max = 200) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
const badRequest = (res, error) => res.status(400).json({ error });

app.get('/health', async (req, res) => {
  try {
    await db.query('SELECT 1');
    res.json({ service: SERVICE, status: 'ok', db: 'ok' });
  } catch (err) {
    res.status(503).json({ service: SERVICE, status: 'error', db: err.message });
  }
});

// POST /api/users/register  {name, email, password, address, city} -> {id, name, email, address, city}
app.post('/api/users/register', async (req, res, next) => {
  try {
    const name = clean(req.body.name, 100);
    const email = clean(req.body.email, 200).toLowerCase();
    const password = typeof req.body.password === 'string' ? req.body.password : '';
    const address = clean(req.body.address);
    const city = clean(req.body.city, 100);

    if (!name) return badRequest(res, 'Enter your name.');
    if (!/^\S+@\S+\.\S+$/.test(email)) return badRequest(res, 'Enter a valid email.');
    if (password.length < 6 || password.length > 72) return badRequest(res, 'Password needs 6 to 72 characters.');
    if (!address || !city) return badRequest(res, 'Enter your address and city.');

    const hash = await bcrypt.hash(password, BCRYPT_ROUNDS);
    const { rows } = await db.query(
      `INSERT INTO users (name, email, password_hash, address, city)
       VALUES ($1, $2, $3, $4, $5)
       ON CONFLICT (email) DO NOTHING
       RETURNING ${PUBLIC_COLUMNS}`,
      [name, email, hash, address, city],
    );
    if (!rows.length) return res.status(409).json({ error: 'That email already has an account' });
    res.status(201).json(toUser(rows[0]));
  } catch (err) { next(err); }
});

// POST /api/users/login  {email, password} -> {id, name, email, address, city}
app.post('/api/users/login', async (req, res, next) => {
  try {
    const email = clean(req.body.email, 200).toLowerCase();
    const password = typeof req.body.password === 'string' ? req.body.password : '';
    const { rows } = await db.query(`SELECT ${PUBLIC_COLUMNS}, password_hash FROM users WHERE email = $1`, [email]);
    const ok = rows.length && (await bcrypt.compare(password, rows[0].password_hash));
    if (!ok) return res.status(401).json({ error: 'Wrong email or password' });
    const { password_hash, ...user } = rows[0];
    res.json(toUser(user));
  } catch (err) { next(err); }
});

// Internal: used by the order service to check a user exists.
// Not reachable from the browser: the gateway only forwards /api/... paths.
app.get('/internal/users/:id', async (req, res, next) => {
  try {
    if (!/^\d+$/.test(req.params.id)) return res.status(404).json({ error: 'User not found' });
    const { rows } = await db.query(`SELECT ${PUBLIC_COLUMNS} FROM users WHERE id = $1`, [req.params.id]);
    if (!rows.length) return res.status(404).json({ error: 'User not found' });
    res.json(toUser(rows[0]));
  } catch (err) { next(err); }
});

app.use((req, res) => res.status(404).json({ error: 'Not found', path: req.path }));

// Bad JSON from the client is a 400; anything else is logged and answered in plain
// text, so the website treats it as "backend unavailable".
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
