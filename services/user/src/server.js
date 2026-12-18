// STRATA user service. YOUR TASK: connect it to the shared strata_db (see ../README.md, "Student guide").
// Until a route is built it answers 501 in plain text, so the website keeps using its demo data.
const express = require('express');
// TODO 1: create src/db.js with a pg Pool that reads DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD,
//         then load it here:  const db = require('./db');

const app = express();
app.use(express.json());

const PORT = Number(process.env.PORT) || 3001;
const SERVICE = 'user';
const todo = (res, what) => res.status(501).type('text').send(`${SERVICE} service: TODO ${what}`);

// TODO 2: run "SELECT 1" against the database here and answer 503 if it fails.
app.get('/health', (req, res) => res.json({ service: SERVICE, status: 'ok', db: 'not connected yet' }));
// TODO 1b: const bcrypt = require('bcryptjs');  never store a password, only bcrypt.hash(password, 10).

// TODO 3: POST /api/users/register {name, email, password, address, city}
//         Check the fields (400 with {"error": "..."} if wrong), lower-case the email,
//         INSERT into users, answer 201 {id, name, email, address, city}.
//         Email already used -> 409 {"error":"That email already has an account"}.
app.post('/api/users/register', (req, res) => todo(res, 'register'));

// TODO 4: POST /api/users/login {email, password}
//         Find the user by email, bcrypt.compare the password with password_hash.
//         Wrong email or password -> 401 {"error":"Wrong email or password"}. Never send password_hash back.
app.post('/api/users/login', (req, res) => todo(res, 'login'));

// TODO 5 (needed by the order service): GET /internal/users/:id -> {id, name, email, address, city} or 404.
app.get('/internal/users/:id', (req, res) => todo(res, 'look up a user'));

app.use((req, res) => res.status(404).json({ error: "Not found", path: req.path }));

const server = app.listen(PORT, () => console.log(`${SERVICE} service listening on ${PORT}`));

// Let docker stop the container cleanly.
for (const sig of ["SIGTERM", "SIGINT"]) {
  process.on(sig, () => server.close(() => process.exit(0)));
}
