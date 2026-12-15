# user service

Owner: Member 2. Node.js 22 + Express, own PostgreSQL database (`user_db`).

Working: data is stored in its database, with tables created by `db/init` the first time the database starts.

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
