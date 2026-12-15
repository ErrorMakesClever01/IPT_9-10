# Day 2 notes: product service (`feature/vijay-product`)

Owner: Vijay (Student 3). Date: 15 Dec 2026.
A reference for what was done on the product service today, why, and the exact commands used.

## Contents

1. [Summary](#1-summary)
2. [Commits on the branch](#2-commits-on-the-branch)
3. [What changed and why](#3-what-changed-and-why)
4. [The Dockerfile, line by line](#4-the-dockerfile-line-by-line)
5. [How the DB password and init scripts work](#5-how-the-db-password-and-init-scripts-work)
6. [Commands, grouped by stage](#6-commands-grouped-by-stage)
7. [Errors and concepts (separate file)](day2-errors-and-concepts.md)
8. [Next steps](#8-next-steps)
9. [Open questions for the mentor](#9-open-questions-for-the-mentor)

---

## 1. Summary

| Area | Before today | After today |
|---|---|---|
| API contract | none | `docs/api-contracts.md`, Product section with all 6 endpoints and 11 gaps |
| Code owners | none | `.github/CODEOWNERS` owns `/services/product/`, `/k8s/product/`, `/monitoring/` |
| Database | not connected | `src/db.js` pg Pool from `DB_*` env vars |
| `/health` | always 200, `db: "not connected yet"` | 200 `db: "ok"` after `SELECT 1`, 503 `db: "down"` if Postgres is unreachable |
| Lint / tests | none | ESLint, Jest + supertest, JUnit XML report for Jenkins |
| Docker image | no Dockerfile, then a 246 MB `node:20` image | multi-stage, Node 22, non-root, **206 MB** |
| Product routes | 501 stubs | still 501 stubs (TODO 3, 4, 5 are next) |

## 2. Commits on the branch

```
a91f3d2 product: DB health check, tests, smaller image
0871ae7 docs: add Product API contract
a81f742 Add CODEOWNERS for product and monitoring
b98159b Add multi-stage Dockerfile for product   (cherry-picked from feature/vijay-codeowners)
c2b71ca Hand-off: remove Dockerfiles and database code for each owner to build   (starting point, from develop)
```

---

## 3. What changed and why

### 3.1 API contract (`docs/api-contracts.md`)
- Documents every endpoint the code has: `GET /health`, `GET /api/products` (+ `?category=`),
  `GET /api/products/:id`, `POST /internal/stock/reserve`, `POST /internal/stock/release`, and the 404 fallback.
- For each: method, path, request body, response with example JSON, status codes, and what it returns **today** vs the **target**.
- Lists 11 gaps, e.g. no validation on `?category` or `qty` (a negative qty on reserve would *add* stock),
  unknown productId gives 409 instead of 404, `price` comes back from `pg` as a string.
- **Why:** the gateway (website) and the order service depend on these shapes. Agreeing them first avoids breaking each other.

### 3.2 CODEOWNERS (`.github/CODEOWNERS`)
```
/services/product/   @vijayragaw
/k8s/product/        @vijayragaw
/monitoring/         @vijayragaw
```
- **Why:** GitHub automatically asks the owner to review any pull request that touches these folders.

### 3.3 Database connection (`src/db.js`) and `/health`
- `src/db.js` creates one `pg` **Pool** (a set of reusable connections) from `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`.
  - `connectionTimeoutMillis: 2000` so `/health` fails fast, inside Docker's 3 s healthcheck timeout.
  - `pool.on('error', ...)` logs a dropped idle connection instead of crashing the service.
- `/health` runs `SELECT 1`:
  - success: `200 {"service":"product","status":"ok","db":"ok"}`
  - failure: `503 {"service":"product","status":"error","db":"down"}`
- On `SIGTERM`/`SIGINT` the server closes and then `db.end()` closes the pool, so `docker stop` is clean.
- **Why:** Docker Compose starts the gateway and order service only when product is `healthy`. A health check that never
  looks at the database would say "healthy" even when the database is down.

### 3.4 ESLint
- `eslint.config.js` (flat config): `@eslint/js` recommended rules, Node globals, CommonJS, Jest globals for `tests/`.
- Script: `npm run lint` runs `eslint .`
- **Why:** catches mistakes (unused variables, undefined names) before code is merged; the Jenkins pipeline will fail on lint errors.

### 3.5 Jest tests
- `tests/server.test.js` uses **supertest** to call the Express app directly, with **no server and no database**:
  `jest.mock('../src/db', ...)` replaces the real Pool with a fake.
- Tests: `/health` 200 when `SELECT 1` works, 503 when it fails, 404 JSON for unknown routes,
  501 for the routes not built yet, plus 4 `test.todo` reminders for the next routes.
- `src/server.js` now ends with `module.exports = app` and only calls `app.listen()` when run directly
  (`if (require.main === module)`), so a test can `require` it without opening port 3002.
- **Why:** CI (Jenkins) has no database; mocking keeps tests fast and reliable.

### 3.6 JUnit report
- `npm run test:ci` runs Jest with the `jest-junit` reporter and writes `reports/junit.xml`.
- Jenkins reads it with `junit 'services/product/reports/*.xml'` to show passed/failed tests per build.
- `reports/` and `coverage/` are in `.gitignore` (generated files, never committed).

### 3.7 `package.json`
```json
"scripts": {
  "start": "node src/server.js",
  "lint": "eslint .",
  "test": "jest",
  "test:ci": "jest --ci --reporters=default --reporters=jest-junit"
}
```
Dev dependencies (not shipped in the image): `eslint`, `@eslint/js`, `globals`, `jest`, `supertest`, `jest-junit`.
`package-lock.json` was regenerated so `npm ci` installs exact versions.

### 3.8 `.dockerignore`
```
node_modules  npm-debug.log  *.log  .git  .gitignore  .env  .env.*
Dockerfile  .dockerignore  tests  eslint.config.js  reports  coverage  README.md  db
```
- **Why:** keeps the build context small and keeps secrets (`.env`), your laptop's `node_modules`, git history and tests out of the image.

### 3.9 Image size: 246 MB to 206 MB
- The old image was based on `node:22-alpine`, which also contains npm, yarn, corepack and C headers that the service never uses.
- Deleting npm with `rm` in a later layer saved **nothing**: Docker layers only add, so files removed later still exist in the earlier layer.
- The fix: the final stage starts from plain `alpine:3.25` and copies in only the `node` binary and its two libraries.
- The `node` binary alone is 124 MB, so about 200 MB is near the floor for a Node image.
- Result: 246 MB to 206 MB on disk (download size 62 MB to 55 MB).

---

## 4. The Dockerfile, line by line

```dockerfile
# ---- Stage 1: install production dependencies only ----
FROM node:22-alpine3.25 AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund \
 && npm cache clean --force

# ---- Stage 2: runtime on plain Alpine with just the node binary ----
FROM alpine:3.25
COPY --from=build /usr/local/bin/node /usr/local/bin/node
COPY --from=build /usr/lib/libstdc++.so.6* /usr/lib/libgcc_s.so.1 /usr/lib/
RUN addgroup -g 1000 node && adduser -u 1000 -G node -s /bin/sh -D node

WORKDIR /app
ENV NODE_ENV=production
COPY --chown=node:node --from=build /app/node_modules ./node_modules
COPY --chown=node:node package.json ./
COPY --chown=node:node src ./src

USER node
EXPOSE 3002
HEALTHCHECK --interval=10s --timeout=3s --retries=5 \
  CMD wget -qO- http://127.0.0.1:3002/health || exit 1
CMD ["node", "src/server.js"]
```

**Stage 1, `build`** (temporary, not kept in the final image)

| Line | What it does and why |
|---|---|
| `FROM node:22-alpine3.25 AS build` | Starts from the official Node 22 + npm image on Alpine 3.25 and names the stage `build` so stage 2 can copy from it. |
| `WORKDIR /app` | Creates `/app` and makes it the current folder (like `cd /app`). |
| `COPY package.json package-lock.json ./` | Copies only the dependency lists first, so Docker can reuse the cached install while they don't change. |
| `RUN npm ci --omit=dev --no-audit --no-fund` | Installs the exact locked versions, skipping dev tools (jest, eslint) and npm's extra network checks. |
| `&& npm cache clean --force` | Deletes npm's download cache, which is no longer needed. |

**Stage 2, runtime** (the image that actually runs)

| Line | What it does and why |
|---|---|
| `FROM alpine:3.25` | Starts again from plain Alpine (about 8 MB, no Node, no npm). This is what makes the image smaller. |
| `COPY --from=build /usr/local/bin/node ...` | Takes only the `node` program from stage 1. |
| `COPY --from=build /usr/lib/libstdc++.so.6* /usr/lib/libgcc_s.so.1 /usr/lib/` | Copies the two system libraries `node` needs. Both stages pin Alpine 3.25 so they match. |
| `RUN addgroup ... && adduser ...` | Creates a normal user `node` (id 1000) so the app does not run as root. |
| `WORKDIR /app` | Sets the app folder again (new stage, fresh image). |
| `ENV NODE_ENV=production` | Express runs in production mode: faster, and no error details shown to users. |
| `COPY --chown=node:node --from=build /app/node_modules ./node_modules` | Brings in the installed libraries (express, pg), owned by the `node` user. |
| `COPY --chown=node:node package.json ./` | Copies `package.json`, which Node reads for the app's details. |
| `COPY --chown=node:node src ./src` | Copies your code. Nothing else (tests, docs, `.env`) goes in. |
| `USER node` | Everything after this, including the running app, uses the non-root user, which is safer if the app is ever attacked. |
| `EXPOSE 3002` | Documents the port the app listens on. It does not publish it; Compose decides that. |
| `HEALTHCHECK --interval=10s --timeout=3s --retries=5` | Docker checks every 10 s, waits at most 3 s, and marks it unhealthy after 5 failures in a row. |
| `CMD wget -qO- http://127.0.0.1:3002/health \|\| exit 1` | The check itself: any error, including the 503 when the DB is down, counts as a failure. |
| `CMD ["node", "src/server.js"]` | The command that starts the service when the container starts. |

Note: `docker-compose.yml` defines its own healthcheck for `product`, which overrides the Dockerfile's when you use Compose.

---

## 5. How the DB password and init scripts work

### Passwords
- Real passwords live **only** in `.env` in the repo root. `.env` is in `.gitignore` and is never committed.
  `.env.example` is the committed template with no real values.
- `.env` has two logins per database:
  - `PRODUCT_DB_ADMIN_PASSWORD`: the `postgres` superuser. For you only, never given to the service.
  - `PRODUCT_DB_USER` / `PRODUCT_DB_PASSWORD`: the service's own limited login (e.g. `product_svc`).
- `docker-compose.yml` passes them as environment variables:
  - `product-db` gets both (admin + app login) so it can create the app login on first start.
  - `product` gets only its own: `DB_HOST=product-db`, `DB_PORT=5432`, `DB_NAME=product_db`, `DB_USER`, `DB_PASSWORD`.
- The code only reads `process.env.DB_*`, so the same code works everywhere; only where the values come from changes:
  - **Local:** `.env` + Docker Compose.
  - **EC2 (planned):** SSM Parameter Store `SecureString`; `deploy.sh` runs `aws ssm get-parameter --with-decryption`,
    writes a `chmod 600` `.env` on the server, then `docker compose up`. Never echo secrets in logs.
  - **Kubernetes (planned):** a `Secret` (created with `kubectl create secret` or by the pipeline, not a committed YAML),
    mapped to `DB_PASSWORD` with `valueFrom.secretKeyRef`.

### Init scripts (run by Postgres, not by the service)
| File | What it does |
|---|---|
| `db/init/01-app-user.sh` (repo root) | Creates the limited login (`APP_DB_USER`), revokes public access, lets it connect only to `product_db`, and makes it owner of the `public` schema. |
| `services/product/db/init/02-products.sh` | Runs `products.sql` **as the app login**, so the service owns its table. |
| `services/product/db/init/products.sql` | Creates the `products` table, an index on `category`, an `updated_at` trigger, and inserts the **8 starting watches**. |

These run **only the first time** `product-db` starts with an **empty volume** (`product-db-data`).
Changing them later, or changing a password in `.env`, has no effect until the volume is recreated (see [day2-errors-and-concepts.md](day2-errors-and-concepts.md)).

---

## 6. Commands, grouped by stage

All commands are from the repo root unless they start with `cd`. They work in PowerShell.

### 6.1 Git: branch setup and the cherry-pick fix
```powershell
git checkout feature/vijay-product
git merge develop                       # bring in the team's latest develop (fast-forward)
git log --oneline -5

# The Dockerfile and CODEOWNERS commits were first made on the wrong branch (feature/vijay-codeowners).
# Copy them onto feature/vijay-product:
git checkout feature/vijay-product
git cherry-pick b8a3dac                 # the Dockerfile commit, now b98159b on this branch
# CODEOWNERS was then committed again directly on this branch (a81f742)
git log --oneline -5                    # check they are now on this branch
```

### 6.2 Install, lint, test
```powershell
cd services/product
npm install                             # installs dependencies + dev tools, updates package-lock.json if needed
npm run lint                            # ESLint, no output means clean
npm test                                # Jest
npm run test:ci                         # Jest + writes reports/junit.xml (what Jenkins runs)
npm audit --omit=dev                    # vulnerabilities in what the image ships (should be 0)
cd ../..
```

### 6.3 Build and run with Docker Compose
```powershell
cp .env.example .env                    # first time only, then set your own passwords
docker images                           # note the product image size before
docker compose build product
docker compose up -d product            # starts product-db too (depends_on)
docker compose ps                       # wait for (healthy)
docker compose logs -f product          # Ctrl+C to stop following
docker images                           # compare the size after
docker image inspect <product-image-name> --format '{{.Config.User}}'   # should print: node
```

### 6.4 Check health and the API (from inside the container)
Port 3002 is not published to your laptop, so `curl localhost:3002` will not connect. Call it from inside Docker:
```powershell
docker compose exec product wget -qO- http://127.0.0.1:3002/health
docker compose exec product wget -S -qO- http://127.0.0.1:3002/api/products            # 501 until TODO 3 is built
docker compose exec product wget -S -qO- http://127.0.0.1:3002/api/products/abyss-300  # 501 until TODO 4 is built
docker compose exec product wget -S -qO- http://127.0.0.1:3002/api/nope                # 404 JSON
curl.exe -i http://localhost:8088/api/products                                          # through the gateway (GATEWAY_PORT)

# See the 503 when the database is down:
docker compose stop product-db
docker compose exec product wget -S -qO- http://127.0.0.1:3002/health
docker compose start product-db
```

### 6.5 Check the database with psql
Use the `PRODUCT_DB_USER` value from your `.env` (example: `product_svc`).
```powershell
docker compose exec product-db psql -U product_svc -d product_db -c '\dt'
docker compose exec product-db psql -U product_svc -d product_db -c '\d products'
docker compose exec product-db psql -U product_svc -d product_db -c 'SELECT count(*) FROM products;'
docker compose exec product-db psql -U product_svc -d product_db -c 'SELECT id, name, category, price, stock FROM products ORDER BY year DESC;'
docker compose exec product-db psql -U product_svc -d product_db        # interactive; \q to quit
```

### 6.6 Commit and push
```powershell
git status
git add .gitignore docs/ services/product
git commit -m "product: <what changed>"
git push origin feature/vijay-product
```

---

## 7. Errors and concepts

Moved to a separate file: **[day2-errors-and-concepts.md](day2-errors-and-concepts.md)**.
It has every error we hit (what we saw, what we checked, the commands and what they mean, the cause and the fix)
and the concepts explained today in plain words.

---

## 8. Next steps

1. **TODO 3:** `GET /api/products` (newest year first, optional `?category=`, `price` converted with `Number()`), plus tests with a mocked `db`.
2. **TODO 4:** `GET /api/products/:id` with `WHERE id = $1`, 404 `{"error":"Product not found"}`, plus tests.
3. **TODO 5:** `POST /internal/stock/reserve` and `/release` in one transaction (`BEGIN` / `COMMIT` / `ROLLBACK`, `client.release()` in `finally`). Agree validation and the 404-vs-409 question with the order service owner first.
4. Add a JSON error handler (malformed JSON, unexpected errors return `{"error": ...}` instead of HTML or a hang).
5. **Jenkinsfile stage** for product: `npm ci`, `npm run lint`, `npm run test:ci`, `junit 'services/product/reports/*.xml'`, then `docker build`.
6. Update `docs/api-contracts.md` as each route is built, and turn the `test.todo` lines into real tests.
7. Open a pull request from `feature/vijay-product` into `develop` when the routes are done.
8. Later: `/k8s/product/` manifests (Deployment, Service, Secret ref) and `/monitoring/`, both owned by you in CODEOWNERS.

## 9. Open questions for the mentor

1. Should an unknown `?category` return **400** or just an empty list `[]`?
2. On reserve, should an unknown `productId` return **404** (separate from the 409 "not enough stock")?
3. What should `/internal/stock/release` return on success, and what if a `productId` is unknown?
4. Is "no auth on `/internal/*`, hidden only because nginx doesn't route it" acceptable, or should we add a shared token?
5. Is the plain-Alpine runtime image (copying the `node` binary) OK for the team, or should we stay on `node:22-alpine` for simplicity?
6. Should the Jenkins pipeline fail on `npm audit` findings, and at what severity?
7. Production DB: Postgres in a container on EC2, or Amazon RDS? This changes `DB_HOST` and how backups work.
8. Who creates the SSM parameters and the Kubernetes Secret, and what naming scheme (e.g. `/strata/prod/PRODUCT_DB_PASSWORD`)?
