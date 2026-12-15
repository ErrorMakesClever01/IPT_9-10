# product service

Owner: Member 3. Node.js 22 + Express, own PostgreSQL database (`product_db`).

Starter only: it answers `GET /health` and returns 501 for everything else.

## Planned API (called by the frontend through the gateway)

| Method | Path | Returns |
|---|---|---|
| GET | /api/products | `Product[]` |
| GET | /api/products/:id | `Product` |

The frontend's demo data in `services/gateway/public/api.js` shows the exact shapes it expects.

## Run

```bash
npm install
npm start            # http://localhost:3002/health
```

Or with everything else: `docker compose up --build` from the repo root.

## Config (environment)

| Variable | Default |
|---|---|
| PORT | 3002 |
| DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD | set by docker-compose.yml from `.env` |
