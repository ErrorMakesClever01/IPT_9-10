# Day 2: errors and concepts (product service)

Companion to [day2-product-notes.md](day2-product-notes.md), which has the summary of changes, the Dockerfile walkthrough
and all commands. This file is for troubleshooting and for the ideas behind the work.

## Contents

1. [Errors we hit and how we fixed them](#1-errors-we-hit-and-how-we-fixed-them)
2. [Concepts explained in plain words](#2-concepts-explained-in-plain-words)

---

## 1. Errors we hit and how we fixed them

Each error follows the same pattern: **what we saw**, **what we checked** (with the commands and what they mean),
**the cause**, and **the fix**. A quick table is at the end.

### 1.1 Docker build fails: stage `build` not found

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

### 1.2 `warning: CRLF will be replaced by LF`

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

### 1.3 Tables missing, or `db: down` after changing a password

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

### 1.4 Commits landed on the wrong branch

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

### 1.5 Image still 246 MB after deleting npm

**What we saw:** after adding `RUN rm -rf /usr/local/lib/node_modules/npm ...` the size did not change.

**What we checked:**
```powershell
docker images                                   # size of each image
docker history <product-image-name>             # size added by each Dockerfile line (layer)
```
- `docker history` lists layers newest first with the size each one added. The base image's layer still held npm.

**Cause:** layers only add. A file deleted in a later layer is hidden, but its bytes stay in the earlier layer.

**Fix:** start the final stage from plain `alpine:3.25` and copy in only the `node` binary and libraries (see section 3.9 of [day2-product-notes.md](day2-product-notes.md)). Result 206 MB.

### 1.6 `curl localhost:3002/health` cannot connect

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

### 1.7 `wget: server returned error: HTTP/1.1 501`

**What we checked:** `docker compose exec product wget -S -qO- http://127.0.0.1:3002/api/products` showed `501 Not Implemented`
and the body `product service: TODO list products`.

**Cause:** the route is still a TODO stub in `src/server.js`. **Fix:** expected until TODO 3 to 5 are built.

### 1.8 Node version mismatch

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

## 2. Concepts explained in plain words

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
