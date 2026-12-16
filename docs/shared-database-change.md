# Change 1: one shared database for all services

**Before:** 3 PostgreSQL containers (`user-db`, `product-db`, `order-db`), one database each, 7 containers in total.
**After:** 1 PostgreSQL container (`db`) with one database, `strata_db`, shared by the user, product and order services. 5 containers in total.

Each service still keeps its own data. Inside `strata_db` every service has its **own login** and its **own schema** with the same name:

| Service | Login (from `.env`) | Schema | Tables |
|---|---|---|---|
| user | `user_svc` | `user_svc` | `users` |
| product | `product_svc` | `product_svc` | `products` |
| order | `order_svc` | `order_svc` | `orders`, `order_items` |

A service can use only its own schema. Each login's `search_path` is set to its schema, so queries like `SELECT * FROM products` work with no code change.

## What changed

| File | Change |
|---|---|
| `docker-compose.yml` | `user-db`, `product-db`, `order-db` replaced by one `db` service (`postgres:16-alpine`, database `strata_db`, port `localhost:5433`, volume `db-data`). All three services now use `DB_HOST=db` and `DB_NAME=strata_db`, and depend on `db`. |
| `db/init/01-app-user.sh` → `db/init/01-app-users.sh` | Creates all three service logins and a schema for each, owned by that login. Removes default access to the database and to the `public` schema. |
| `services/user/db/init/02-users.sh` | Creates the `users` table in the `user_svc` schema. |
| `services/product/db/init/02-products.sh` → `03-products.sh` | Creates `products` and loads the 8 watches into the `product_svc` schema. |
| `services/order/db/init/02-orders.sh` → `04-orders.sh` | Creates `orders` and `order_items` in the `order_svc` schema. |
| `.env.example` (and your local `.env`) | The three `*_DB_ADMIN_PASSWORD` values became one `DB_ADMIN_PASSWORD`. In your `.env` I kept your old user admin password as the new `DB_ADMIN_PASSWORD`. The service logins and passwords did not change. |
| `services/product/src/db.js` | Default database name is now `strata_db`. |
| `README.md`, each service `README.md`, `docs/api-contracts.md`, the comments in the `.sql` files and `server.js` | Updated to show the shared database, the new port and the new `psql` commands. |

The table definitions (`users.sql`, `products.sql`, `orders.sql`) did not change, apart from their header comments.

## What you need to do once

The old database volumes don't hold the new layout, so start fresh once (this deletes local data):

```bash
docker compose down -v --remove-orphans   # removes the old user-db / product-db / order-db and their volumes
docker compose up -d --build
docker compose ps                          # 5 containers: gateway, user, product, order, db
```

## Useful commands

```bash
docker compose exec db psql -U product_svc -d strata_db -c '\dt'              # product tables
docker compose exec db psql -U product_svc -d strata_db -c 'select count(*) from products'   # 8
docker compose exec db psql -U postgres -d strata_db -c '\dn'                 # list the schemas (admin)
psql -h localhost -p 5433 -U product_svc -d strata_db                         # from your laptop
```

## How I checked it

I ran the four init scripts in order on a PostgreSQL 16 server with the example `.env` values:

- All 4 tables were created, each owned by its own service login, in its own schema.
- `product_svc` reads `SELECT count(*) FROM products` with no schema name and gets 8.
- `order_svc` reading `user_svc.users` fails with "permission denied for schema user_svc", as it should.
- Creating a table in `public` fails for the service logins.
- `order_svc` can insert into `orders`.

`docker compose config` also passes. I couldn't run the full `docker compose up` because Docker isn't available where I tested, so please run the commands above once on your laptop.

## Not changed

- The order service still checks users and products by calling those services over HTTP, not by reading their tables.
- `docs/day2-errors-and-concepts.md` and `docs/day2-product-notes.md` are your Day 2 notes, so they still describe the old per-service databases.
- Nothing was committed or pushed. The changes are in your working folder on `feature/vijay-product`.

## Follow-up: missing Dockerfiles

`docker compose up --build` failed with `target order: failed to read dockerfile`, because only the product service had a
Dockerfile. I added:

- `services/user/Dockerfile` and `services/order/Dockerfile`: copies of the product Dockerfile (multi-stage, non-root
  `node` user, HEALTHCHECK) with the port changed to 3001 and 3003.
- `services/gateway/Dockerfile`: `nginxinc/nginx-unprivileged:1.27-alpine`, multi-stage, `nginx -t` at build time,
  non-root, port 8080, HEALTHCHECK on `/health`.

These are tasks for the user, order and gateway owners, so they can replace these files with their own.
