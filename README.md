# STRATA: watch store on microservices (IPT DevOps project)

STRATA is an online watch store. People can browse watches, sign up, log in, fill a bag and place orders.
We build it as **4 microservices**, each with its own **PostgreSQL** database, and run it with Docker, Jenkins,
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
      user_db    product_db  order_db     PostgreSQL 16, one per service
```

Each service owns its own data. No service reads another service's database. Each database has two logins: the
`postgres` superuser for admin work only, and the service's own login (for example `product_svc`), which can use
only its own database and has no admin rights. The service gets only its own login. If the order service needs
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
db/init/             creates each service's own limited database login on first start
docker-compose.yml   runs everything locally
.env.example         copy to .env (git-ignored) for local passwords
```

Still to come: `infra/terraform`, `jenkins-library`, `k8s`, `monitoring` and `docs/`.

## Current state

- **Gateway:** the website is finished. nginx serves it and forwards `/api/...` to the services.
- **Product:** working. `GET /api/products` and `GET /api/products/:id` read from `product_db`, which is created
  and filled with the 8 starting watches the first time it starts (see `services/product/README.md`).
- **User, order:** starters. `GET /health` works, and every other route returns `501 not implemented yet`.
  They receive their database settings but don't use the database yet.
- Until a service answers, the website uses its built-in demo data for that part (accounts and orders for now).
  When a service answers on `/api`, the site switches to **API live** by itself.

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
| user_db | 5432 | localhost:5433 |
| product_db | 5432 | localhost:5434 |
| order_db | 5432 | localhost:5435 |

Port 8080 on the laptop is left free for Jenkins. The databases are only reachable from your own laptop.

## Run it locally

You need Docker Desktop.

```bash
cp .env.example .env          # then set your own passwords in .env
docker compose up -d --build
docker compose ps             # all 7 containers should say (healthy)
```

- Website: http://localhost:8088
- Gateway health: http://localhost:8088/health
- Service health (from inside the stack): `docker compose exec gateway wget -qO- http://product:3002/health`
- Database shell: `docker compose exec product-db psql -U product_svc -d product_db`
- Logs: `docker compose logs -f product`
- Stop: `docker compose down` (add `-v` to delete the database data too)
- The database logins are created only the first time a database starts empty. If you change a password in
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

## Docker images

Every image uses a multi-stage build and runs as a non-root user. The Node.js services use `node:22-alpine` and run
as `node`. The gateway uses `nginx-unprivileged`, checks its config while building, and runs as `nginx`.

## Notes

- Product photos are free Unsplash stand-ins from `images.unsplash.com`. Some show the original maker's name on
  the dial, so replace them with our own photos before the final demo (`img` field in `api.js`).
- Fonts, GSAP and Lenis load from CDNs, so the browser needs internet access.
