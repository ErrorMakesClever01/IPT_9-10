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
7. [Errors we hit and how we fixed them](#7-errors-we-hit-and-how-we-fixed-them)
8. [Concepts explained in plain words](#8-concepts-explained-in-plain-words)
9. [Next steps](#9-next-steps)
10. [Open questions for the mentor](#10-open-questions-for-the-mentor)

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
Changing them later, or changing a password in `.env`, has no effect until the volume is recreated (see section 7).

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

## 7. Errors we hit and how we fixed them

Each error follows the same pattern: **what we saw**, **what we checked** (with the commands and what they mean),
**the cause**, and **the fix**. A quick table is at the end.

### 7.1 Docker build fails: stage `build` not found

**What we saw:** `docker compose build product` stopped at a line like `COPY --from=build /app/node_modules ./node_modules`,
with an error that the stage or image `build` could not be found.

**What we checked:**
```powershell
Get-Content services/product/Dockerfile        # print the Dockerfile (PowerShell's "cat")
Select-String -Path services/product/Dockerfile -Pattern '^FROM'   # list only the FROM lines
```
- `Get-Content` shows the whole file so you can read it.
- `Select-String ... -Pattern '^FROM'` is PowerShell's `grep`: it shows every line starting with `FROM`, i.e. every stage.
  We looked for a line ending in `AS build`.

**Cause:** `--from=build` copies from a stage named `build`. If no `FROM ... AS build` line exists
(the first stage was missing or not named), Docker treats `build` as an image name and fails.

**Fix:** name the first stage: `FROM node:22-alpine3.25 AS build`. The word after `AS` must match the word after `--from=`.
Then rebuild:
```powershell
docker compose build product                    # rebuild only the product image
```

### 7.2 `warning: CRLF will be replaced by LF`

**What we saw:** `git add` or `git diff` printed `warning: CRLF will be replaced by LF in .gitignore`.

**What we checked:**
```powershell
Get-Content .gitattributes                      # see the repo's line-ending rule
git diff --stat                                 # which files changed and how many lines
```
- `.gitattributes` contains `* text=auto eol=lf`: "store every text file with LF line endings".
- `git diff --stat` showed only the lines we really changed, so nothing was broken.

**Cause:** Windows editors save line endings as CRLF; the repo rule says LF. Git converts on commit and warns you.

**Fix:** none needed; it is only a warning. To avoid it, set the editor to LF for this repo
(VS Code: click `CRLF` in the bottom bar and choose `LF`). LF matters because shell scripts with CRLF
(like `02-products.sh`) fail inside Linux containers.

### 7.3 Tables missing, or `db: down` after changing a password

**What we saw:** `\dt` printed "Did not find any relations", or `/health` returned `"db":"down"` even though `product-db` was running.

**What we checked:**
```powershell
docker compose ps                                                     # is product-db running and (healthy)?
docker compose logs product                                           # the service's log: look for "health check: database unreachable" and the reason
docker compose logs product-db                                        # the database's log: look for "password authentication failed"
docker compose exec product-db psql -U product_svc -d product_db -c '\dt'   # does the products table exist?
docker volume ls                                                      # list volumes; product-db-data holds the database files
```
- `ps` shows each container's state and health.
- `logs <service>` prints what that container wrote; add `-f` to keep following new lines.
- `exec product-db psql ... -c '\dt'` runs one psql command inside the database container: `-U` user, `-d` database, `-c` command; `\dt` = "list tables".
- `docker volume ls` shows the stored data. If the volume is older than the init scripts or the new password, they were never applied.

**Cause:** Postgres runs `/docker-entrypoint-initdb.d` scripts **only when the data volume is empty**.
An existing volume keeps its old tables (or none) and its old passwords.

**Fix:**
```powershell
docker compose down -v                  # stop everything AND delete volumes (-v). Deletes ALL data in all three DBs.
docker compose up -d --build            # rebuild images and start again; init scripts now run on the fresh volume
```

### 7.4 Commits landed on the wrong branch

**What we saw:** the Dockerfile and CODEOWNERS commits were on `feature/vijay-codeowners`, not `feature/vijay-product`.

**What we checked:**
```powershell
git branch                                  # which branch am I on? (marked with *)
git log --oneline --all --graph -10         # last commits on every branch, drawn as a tree
git reflog -15                              # every move of HEAD: checkouts, commits, cherry-picks
```
- `git branch` lists local branches; `*` is the current one.
- `git log --oneline --all --graph` shows one line per commit across all branches, with lines showing where they split.
- `git reflog` is git's diary of where you have been; useful to find a "lost" commit id.

**Cause:** the commits were made while `feature/vijay-codeowners` was checked out.

**Fix:**
```powershell
git checkout feature/vijay-product          # switch to the right branch
git cherry-pick b8a3dac                     # copy that one commit onto this branch (gets a new id, b98159b)
git log --oneline -5                        # confirm it is there
```
`cherry-pick` copies a single commit's changes onto the current branch as a new commit. The original stays on the other branch.

### 7.5 Image still 246 MB after deleting npm

**What we saw:** after adding `RUN rm -rf /usr/local/lib/node_modules/npm ...` the size did not change.

**What we checked:**
```powershell
docker images                                   # size of each image
docker history <product-image-name>             # size added by each Dockerfile line (layer)
```
- `docker history` lists layers newest first with the size each one added. The base image's layer still held npm.

**Cause:** layers only add. A file deleted in a later layer is hidden, but its bytes stay in the earlier layer.

**Fix:** start the final stage from plain `alpine:3.25` and copy in only the `node` binary and libraries (section 3.9). Result 206 MB.

### 7.6 `curl localhost:3002/health` cannot connect

**What we checked:**
```powershell
docker compose ps product                       # the PORTS column is empty for product: no port published
docker compose port product 3002                # asks "which host port maps to 3002?"; error = none
```
**Cause:** `docker-compose.yml` has no `ports:` for `product`; only the gateway is published. The service is reachable only inside Docker's network.

**Fix:** call it from inside a container:
```powershell
docker compose exec product wget -qO- http://127.0.0.1:3002/health
```
`wget -qO-` = quiet, write the response to the screen. Add `-S` to also print the HTTP status and headers.

### 7.7 `wget: server returned error: HTTP/1.1 501`

**What we checked:** `docker compose exec product wget -S -qO- http://127.0.0.1:3002/api/products` showed `501 Not Implemented`
and the body `product service: TODO list products`.

**Cause:** the route is still a TODO stub in `src/server.js`. **Fix:** expected until TODO 3 to 5 are built.

### 7.8 Node version mismatch

**What we checked:** `Select-String -Path services/product/Dockerfile -Pattern 'node:'` showed `node:20-alpine`,
while `package.json` has `"engines": { "node": ">=22" }`.

**Fix:** both Dockerfile stages now use Node 22. Check inside the container with
`docker compose exec product node -v` (prints the Node version).

### Quick table

| Symptom | Cause | Fix |
|---|---|---|
| `COPY --from=build` fails | no stage named `build` | `FROM ... AS build` |
| CRLF warning | Windows line endings, repo wants LF | harmless; set editor to LF |
| no tables / `db: down` after password change | init scripts and passwords apply only on an empty volume | `docker compose down -v` then `up -d --build` (wipes data) |
| commits on wrong branch | wrong branch checked out | `git cherry-pick <id>` on the right branch |
| `rm` didn't shrink image | layers only add | final stage from plain Alpine |
| `curl localhost:3002` fails | port not published | `docker compose exec product wget ...` |
| 501 from product routes | TODO stubs | build TODO 3 to 5 |
| `node:20` vs `>=22` | mismatch | Node 22 in both stages |

---

## 8. Concepts explained in plain words

**Image and container.** An *image* is a packaged, read-only snapshot of an app and everything it needs (like a recipe plus ingredients).
A *container* is a running copy of an image (the cooked dish). One image can run as many containers.

**Layers.** Every Dockerfile line that changes files (`FROM`, `COPY`, `RUN`) adds a *layer* on top of the previous ones.
Layers are cached and reused, which makes rebuilds fast, and they only ever add: deleting a file later does not remove it from an earlier layer.

**Multi-stage build.** A Dockerfile with more than one `FROM`. Early stages do the heavy work (install packages with npm),
and the last stage copies only the results it needs with `COPY --from=<stage>`. Everything else from the early stages, such as npm and caches,
is thrown away, so the final image is smaller and has fewer things that could have security holes.

**Build context and `.dockerignore`.** When you run `docker build ./services/product`, Docker first sends that whole folder
(the *build context*) to the Docker engine. `COPY` can only see files in the context. `.dockerignore` lists files to leave out of the context,
like `.gitignore` for Docker: it keeps secrets (`.env`), your laptop's `node_modules`, `.git` and tests out, and makes builds faster.

**`-d` (detached).** `docker compose up -d` starts containers in the background and gives your terminal back.
Without `-d`, the logs stream in your terminal and Ctrl+C stops the containers. With `-d`, use `docker compose logs -f` to watch logs.

**`docker compose` basics.**
`build` builds images; `up -d` creates and starts containers (and builds with `--build`); `ps` lists them with health;
`logs` shows output; `exec <service> <command>` runs a command inside a running container;
`stop`/`start` pause and resume; `down` removes containers and the network; `down -v` also deletes volumes (data).

**Volume.** Storage that lives outside the container, so data survives restarts and rebuilds. `product-db-data` holds Postgres's files.
Deleting the container keeps the data; deleting the volume (`down -v`) erases it.

**`/docker-entrypoint-initdb.d`.** A special folder in the official Postgres image. On the **first start with an empty data volume**,
Postgres runs every `.sh` and `.sql` file in it, in name order (`01-...` before `02-...`). Compose mounts our scripts there.
On every later start they are skipped, because the database already exists.

**Healthcheck.** A small command Docker runs regularly inside the container (ours: `wget` to `/health`).
Success means `healthy`; several failures in a row mean `unhealthy`. Compose's `depends_on: condition: service_healthy`
waits for it, so the gateway and order service start only after product is ready. A good healthcheck tests real dependencies (the database), not just "the process is alive".

**HTTP status codes used today.** `200` OK; `404` not found; `409` conflict (e.g. not enough stock);
`501` not implemented (TODO stubs); `503` service unavailable (database down).

**Image size vs content size.** `docker images` shows two numbers on newer Docker versions.
*Disk usage* (206 MB) is how much space the unpacked image takes on your disk.
*Content size* (about 55 MB) is the compressed size that is downloaded or pushed to a registry. Both went down.

**CRLF vs LF.** The invisible characters at the end of each line. Windows uses CRLF (`\r\n`), Linux and macOS use LF (`\n`).
Linux shells read the extra `\r` as part of the command, so scripts with CRLF can fail in containers.
`.gitattributes` (`* text=auto eol=lf`) makes git store LF.

**Least-privilege database user.** Give each program only the access it needs. The service logs in as `product_svc`, which can use only
`product_db` and cannot create databases, create users or act as superuser. The `postgres` admin password is never given to the service.
If the service were hacked, the attacker could reach only the product table, not the user or order databases.

**Environment variables and secrets.** Settings passed to a program from outside (`process.env.DB_PASSWORD`), so the same code
runs everywhere and passwords never live in code or git. Locally they come from `.env`; on EC2 from SSM Parameter Store; on Kubernetes from a Secret.

**Connection pool.** Opening a database connection is slow, so `pg.Pool` keeps a few open and lends them to each query.
`db.query(...)` borrows one and gives it back automatically.

**Parameterized queries (`$1`).** `db.query('SELECT * FROM products WHERE id = $1', [id])` sends the value separately from the SQL,
so user input can never change the query. Never build SQL by gluing strings together (SQL injection).

**Non-root user.** `USER node` makes the app run as a normal user. If someone breaks into the app, they cannot change the container's system files.

**`npm ci` vs `npm install`.** `npm ci` installs exactly what `package-lock.json` says and fails if it doesn't match `package.json`:
repeatable, used in Docker and CI. `npm install` may update the lock file: used on your laptop when adding packages.
`--omit=dev` skips dev tools like jest and eslint.

**Lint, unit test, mock, JUnit.** *Lint* (ESLint) reads code without running it and flags mistakes.
A *unit test* (Jest) runs a small piece of code and checks the result. A *mock* is a fake stand-in (our fake `db`) so tests don't need a real database.
*JUnit XML* is a standard report format; Jenkins reads it to show which tests passed or failed.

**CODEOWNERS.** A GitHub file mapping folders to people. Pull requests touching those folders automatically request a review from the owner.

**Git branch and cherry-pick.** A *branch* is a separate line of work. `cherry-pick` copies one chosen commit from another branch onto the current one.

---

## 9. Next steps

1. **TODO 3:** `GET /api/products` (newest year first, optional `?category=`, `price` converted with `Number()`), plus tests with a mocked `db`.
2. **TODO 4:** `GET /api/products/:id` with `WHERE id = $1`, 404 `{"error":"Product not found"}`, plus tests.
3. **TODO 5:** `POST /internal/stock/reserve` and `/release` in one transaction (`BEGIN` / `COMMIT` / `ROLLBACK`, `client.release()` in `finally`). Agree validation and the 404-vs-409 question with the order service owner first.
4. Add a JSON error handler (malformed JSON, unexpected errors return `{"error": ...}` instead of HTML or a hang).
5. **Jenkinsfile stage** for product: `npm ci`, `npm run lint`, `npm run test:ci`, `junit 'services/product/reports/*.xml'`, then `docker build`.
6. Update `docs/api-contracts.md` as each route is built, and turn the `test.todo` lines into real tests.
7. Open a pull request from `feature/vijay-product` into `develop` when the routes are done.
8. Later: `/k8s/product/` manifests (Deployment, Service, Secret ref) and `/monitoring/`, both owned by you in CODEOWNERS.

## 10. Open questions for the mentor

1. Should an unknown `?category` return **400** or just an empty list `[]`?
2. On reserve, should an unknown `productId` return **404** (separate from the 409 "not enough stock")?
3. What should `/internal/stock/release` return on success, and what if a `productId` is unknown?
4. Is "no auth on `/internal/*`, hidden only because nginx doesn't route it" acceptable, or should we add a shared token?
5. Is the plain-Alpine runtime image (copying the `node` binary) OK for the team, or should we stay on `node:22-alpine` for simplicity?
6. Should the Jenkins pipeline fail on `npm audit` findings, and at what severity?
7. Production DB: Postgres in a container on EC2, or Amazon RDS? This changes `DB_HOST` and how backups work.
8. Who creates the SSM parameters and the Kubernetes Secret, and what naming scheme (e.g. `/strata/prod/PRODUCT_DB_PASSWORD`)?
