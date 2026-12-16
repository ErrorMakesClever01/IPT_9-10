# product service

Owner: Vijay. Node.js 22 + Express, serves the watch catalogue from its its own schema (`product_svc`) in the shared PostgreSQL database (`strata_db`).

Your task: build the database code. The routes in `src/server.js` answer 501 until you do (see the Student guide below).

## API (called by the website through the gateway)

| Method | Path | Returns |
|---|---|---|
| GET | /api/products | all products, newest year first |
| GET | /api/products?category=dive | products in one category (dive, chrono, dress, field, limited) |
| GET | /api/products/:id | one product, or 404 `{ "error": "Product not found" }` |
| GET | /health | `{ status: "ok", db: "ok" }`, or 503 if the database can't be reached |

A product looks like this (the same shape as the demo data in `services/gateway/public/api.js`):

```json
{ "id": "abyss-300", "name": "Abyss 300", "category": "dive", "price": 640, "size": "41 mm",
  "stock": 24, "year": 2026, "movement": "Automatic, 42 h reserve", "water": "300 m",
  "tagline": "A blue-dial diver ...", "notes": ["Ceramic unidirectional bezel", "..."],
  "img": "1606387318469-bada9b642157" }
```

## Files

```
src/server.js            the API routes (TODOs for you)
src/db.js                YOU create it: connection pool to strata_db
db/init/products.sql     creates the products table and loads the 8 starting watches
db/init/03-products.sh   runs products.sql as product_svc when strata_db is first created
```

## Database

The table and starting data are created automatically **only the first time** `strata_db` starts with an empty
volume. To start over with a fresh catalogue (this deletes all data in the shared database):

```bash
docker compose down -v
docker compose up -d --build
```

Look at the data:

```bash
docker compose exec db psql -U product_svc -d strata_db -c "select id, name, price, stock from products"
```

## Config (environment)

| Variable | Default |
|---|---|
| PORT | 3002 |
| DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD | set by docker-compose.yml from `.env` |

## Run without Docker

Needs a reachable PostgreSQL with the table above. `npm install`, then
`DB_HOST=localhost DB_PORT=5433 DB_NAME=strata_db DB_USER=product_svc DB_PASSWORD=... npm start`.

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
| DB_USER | `PRODUCT_DB_USER` | the service's own login, e.g. `product_svc` |
| DB_PASSWORD | `PRODUCT_DB_PASSWORD` | your chosen password |

`DB_ADMIN_PASSWORD` is the `postgres` admin password. It's for you only, never for the service.
If you change a password after the database was created, run `docker compose down -v` once (this wipes the data).

### 2. Write the Dockerfile (multi-stage, non-root)

Hints, not the answer:
- Stage 1 `FROM node:22-alpine AS deps`: copy `package.json` and `package-lock.json`, run `npm ci --omit=dev`.
- Stage 2 `FROM node:22-alpine`: copy `node_modules` from stage 1, then `package.json` and `src/`.
- Set `NODE_ENV=production`, switch to the built-in non-root user with `USER node`, `EXPOSE 3002`.
- Add a `HEALTHCHECK` that calls `http://127.0.0.1:3002/health` with `wget -qO-`.
- Start with `CMD ["node", "src/server.js"]`. `.dockerignore` already keeps `node_modules` and `.env` out.

```bash
docker build -t strata-product ./services/product          # from the repo root
docker image inspect strata-product --format '{{.Config.User}}'   # should print: node
```

### 3. Run it with everything else

```bash
docker compose up -d --build
docker compose ps                    # wait for (healthy)
docker compose logs -f product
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
docker compose exec db psql -U product_svc -d strata_db          # as the service login
\dt                                   # list tables (products)
\d products          # columns of a table
\q                                    # quit
```
From your laptop (with a psql client): `psql -h localhost -p 5433 -U product_svc -d strata_db`.

### 6. Test

```bash
docker compose exec gateway wget -qO- http://product:3002/health
```
Then use the website at http://localhost:8088. When your routes answer with JSON, the site stops using demo data
for them. Ask your team lead if you get stuck.
