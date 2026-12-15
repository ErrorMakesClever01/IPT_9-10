# order service

Owner: Member 4. Node.js 22 + Express, own PostgreSQL database (`order_db`).

Working: data is stored in its database, with tables created by `db/init` the first time the database starts.

## Planned API (called by the frontend through the gateway)

| Method | Path | Body | Returns |
|---|---|---|---|
| POST | /api/orders | `{userId, items: [{productId, qty}]}` | `Order` |
| GET | /api/orders?userId= | | `Order[]` |

The frontend's demo data in `services/gateway/public/api.js` shows the exact shapes it expects.

## Run

```bash
npm install
npm start            # http://localhost:3003/health
```

Or with everything else: `docker compose up --build` from the repo root.

## Config (environment)

| Variable | Default |
|---|---|
| PORT | 3003 |
| DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD | set by docker-compose.yml from `.env` |
