# STRATA: watch store on microservices (IPT DevOps project)

STRATA is an online watch store. People can browse watches, sign up, log in, fill a bag and place orders.
We build it as **4 microservices** that share one **PostgreSQL** database (each service has its own schema in it), and run it with Docker, Jenkins,
Terraform on AWS, Kubernetes and Prometheus/Grafana.

## Architecture

```
                 browser
                    |
            http://localhost:8088
                    |
        +-----------------------+
        |  gateway (nginx)      |  serves the website, forwards /api/...
        +-----------------------+
          |          |         |
   /api/users  /api/products  /api/orders
          |          |         |
       +------+  +---------+  +-------+
       | user |  | product |  | order |   Node.js 22 + Express
       +------+  +---------+  +-------+
          |          |         |
        +-------------------------+
        |  strata_db (PostgreSQL) |       one shared database, PostgreSQL 16
        |  schemas: user_svc,     |       each service uses only its own schema
        |  product_svc, order_svc |
        +-------------------------+
```

All services share one database, `strata_db`, but each service still owns its own data: it has its own login
(for example `product_svc`) and its own schema with the same name, and it can use only that schema. No service reads
another service's tables. The `postgres` superuser is for admin work only, and the service logins have no admin rights. The service gets only its own login. If the order service needs
a user or product, it calls that service over HTTP (`USER_SERVICE_URL`, `PRODUCT_SERVICE_URL`).

## Team

| Member | Service | DevOps area |
|---|---|---|
| Kamesh | Frontend + API gateway (`services/gateway`) | Ingress |
| Bhuvaneshwari | User service (`services/user`) | Terraform / AWS |
| Vijay | Product service (`services/product`) | Prometheus / Grafana monitoring |
| Shilo | Order service (`services/order`) | Jenkins / Trivy |

## Folder layout

```
services/
  gateway/   nginx.conf, Dockerfile, public/ (the website: index.html, app.js, api.js, styles.css)
  user/      src/server.js, package.json, Dockerfile, README.md
  product/   src/server.js, package.json, Dockerfile, README.md
  order/     src/server.js, package.json, Dockerfile, README.md
db/init/             creates each service's own limited login and schema in strata_db on first start
docker-compose.yml   runs everything locally
.env.example         copy to .env (git-ignored) for local passwords
```

Still to come: `infra/terraform`, `jenkins-library`, `k8s`, `monitoring` and `docs/`.

## Current state (your starting point)

- **Gateway:** the website is finished. You write its Dockerfile (see `services/gateway/README.md`).
- **User, product, order:** the API routes are TODO stubs that answer 501, so the website uses its demo data.
  Each owner writes the Dockerfile, connects the service to its database and builds the routes.
  **Start with the Student guide in your service's README.**
- The database tables are created automatically by `db/init` scripts the first time the shared database starts.

## Branches and workflow

| Branch | Who | Purpose |
|---|---|---|
| `main` | mentor approves | Release branch. Only finished, reviewed work. |
| `develop` | everyone, through PRs | Team integration branch |
| `feature/kamesh-gateway` | Kamesh | Gateway and frontend |
| `feature/bhuvaneshwari-user` | Bhuvaneshwari | User service |
| `feature/vijay-product` | Vijay | Product service |
| `feature/shilo-order` | Shilo | Order service |

Rules:

1. Work only on your own branch. Start by bringing it up to date: `git checkout <your-branch>`, then `git merge develop`.
2. Commit small, clear changes, then `git push -u origin <your-branch>`.
3. Open a pull request from your branch into `develop`. Say what changed, why, and how you tested it.
4. `develop` goes into `main` only through a PR that the mentor approves.
5. **No direct pushes** to `main` or `develop`.
6. **No secrets in git:** no `.env`, passwords, AWS keys or `.pem` files. Put examples in `.env.example`.

## Ports

| What | Inside Docker | On your laptop |
|---|---|---|
| Website / gateway | 8080 | http://localhost:8088 |
| User service | 3001 | not published (reach it through the gateway) |
| Product service | 3002 | not published |
| Order service | 3003 | not published |
| strata_db (shared database) | 5432 | localhost:5433 |

Port 8080 on the laptop is left free for Jenkins. The database is only reachable from your own laptop.

## Run it locally

You need Docker Desktop, and the four Dockerfiles (see above).

```bash
cp .env.example .env          # then set your own passwords in .env
docker compose up -d --build
docker compose ps             # all 5 containers should say (healthy)
```

- Website: http://localhost:8088
- Gateway health: http://localhost:8088/health
- Service health (from inside the stack): `docker compose exec gateway wget -qO- http://product:3002/health`
- Database shell: `docker compose exec db psql -U product_svc -d strata_db`
- Logs: `docker compose logs -f product`
- Stop: `docker compose down` (add `-v` to delete the database data too)
- The database logins are created only the first time the database starts empty. If you change a password in
  `.env` later, run `docker compose down -v` once so they are created again (this deletes the data).

To work on one service without Docker: `cd services/product`, `npm install`, `npm start`.

## Planned APIs

The website calls these through the gateway. `services/gateway/public/api.js` has the demo data with the exact shapes.

**User service**

| Method | Path | Body | Returns |
|---|---|---|---|
| POST | `/api/users/register` | `{name, email, password}` | `{id, name, email}` |
| POST | `/api/users/login` | `{email, password}` | `{id, name, email}` |

**Product service**

| Method | Path | Returns |
|---|---|---|
| GET | `/api/products` | `Product[]` |
| GET | `/api/products/:id` | `Product` |

**Order service**

| Method | Path | Body | Returns |
|---|---|---|---|
| POST | `/api/orders` | `{userId, items: [{productId, qty}]}` | `Order` |
| GET | `/api/orders?userId=` | | `Order[]` |

Every service also has `GET /health`.

## Docker images (your task)

Every service needs its own Dockerfile: multi-stage, running as a non-root user, with a HEALTHCHECK.
Until they exist, `docker compose up --build` fails. Hints are in each service's README.

## Notes

- Product photos are free Unsplash stand-ins from `images.unsplash.com`. Some show the original maker's name on
  the dial, so replace them with our own photos before the final demo (`img` field in `api.js`).
- Fonts, GSAP and Lenis load from CDNs, so the browser needs internet access.
