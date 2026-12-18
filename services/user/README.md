# user service

Owner: Member 2. Node.js 22 + Express, its own schema (`user_svc`) in the shared PostgreSQL database (`strata_db`).

Your task: build the database code. The routes in `src/server.js` answer 501 until you do (see the Student guide below).

## Planned API (called by the frontend through the gateway)

| Method | Path | Body | Returns |
|---|---|---|---|
| POST | /api/users/register | `{name, email, password}` | `{id, name, email}` |
| POST | /api/users/login | `{email, password}` | `{id, name, email}` |

The frontend's demo data in `services/gateway/public/api.js` shows the exact shapes it expects.

## Run

```bash
npm install
npm start            # http://localhost:3001/health
```

Or with everything else: `docker compose up --build` from the repo root.

## Config (environment)

| Variable | Default |
|---|---|
| PORT | 3001 |
| DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD | set by docker-compose.yml from `.env` |

## Student guide

Your job: write this service's Dockerfile, connect it to the shared `strata_db`, and build the TODO routes in `src/server.js`.
The database tables are already created for you by `db/init` the first time `strata_db` starts.

### 1. Credentials (never commit real passwords)

```bash
cp .env.example .env      # in the repo root, then pick your OWN local passwords in .env
```

`.env` is git-ignored: never commit it, and never put a real password in any other file.
docker-compose.yml reads `.env` and gives this service only its own login:

| Variable in the container | Comes from `.env` | Value |
|---|---|---|
| DB_HOST | (fixed) | `db` (the shared database's name in docker-compose.yml) |
| DB_PORT | (fixed) | `5432` (inside Docker) |
| DB_NAME | (fixed) | `strata_db` (shared by all services) |
| DB_USER | `USER_DB_USER` | the service's own login, e.g. `user_svc` |
| DB_PASSWORD | `USER_DB_PASSWORD` | your chosen password |

`DB_ADMIN_PASSWORD` is the `postgres` admin password. It's for you only, never for the service.
If you change a password after the database was created, run `docker compose down -v` once (this wipes the data).

### 2. Write the Dockerfile (multi-stage, non-root)

Hints, not the answer:
- Stage 1 `FROM node:22-alpine AS deps`: copy `package.json` and `package-lock.json`, run `npm ci --omit=dev`.
- Stage 2 `FROM node:22-alpine`: copy `node_modules` from stage 1, then `package.json` and `src/`.
- Set `NODE_ENV=production`, switch to the built-in non-root user with `USER node`, `EXPOSE 3001`.
- Add a `HEALTHCHECK` that calls `http://127.0.0.1:3001/health` with `wget -qO-`.
- Start with `CMD ["node", "src/server.js"]`. `.dockerignore` already keeps `node_modules` and `.env` out.

```bash
docker build -t strata-user ./services/user          # from the repo root
docker image inspect strata-user --format '{{.Config.User}}'   # should print: node
```

### 3. Run it with everything else

```bash
docker compose up -d --build
docker compose ps                    # wait for (healthy)
docker compose logs -f user
```

### 4. Connect to the database

- Create `src/db.js`: `const { Pool } = require('pg')`, then `new Pool({ host, port, database, user, password })`
  from the `DB_*` variables above, and `module.exports = pool`. (`pg` is already in package.json.)
- Query outline: `const { rows } = await db.query('SELECT ... FROM ... WHERE id = $1', [id])`.
  Always use `$1, $2` parameters, never glue user input into SQL.
- Make `/health` run `SELECT 1` and answer 503 if it fails.
- For several statements that must all succeed: `const c = await db.connect()`, then `BEGIN` ... `COMMIT`
  (or `ROLLBACK` on error), and `c.release()` in `finally`.

### 5. Check the database with psql

```bash
docker compose exec db psql -U user_svc -d strata_db          # as the service login
\dt                                   # list tables (users)
\d users          # columns of a table
\q                                    # quit
```
From your laptop (with a psql client): `psql -h localhost -p 5433 -U user_svc -d strata_db`.

### 6. Test

```bash
docker compose exec gateway wget -qO- http://user:3001/health
```
Then use the website at http://localhost:8088. When your routes answer with JSON, the site stops using demo data
for them. Ask your team lead if you get stuck.
