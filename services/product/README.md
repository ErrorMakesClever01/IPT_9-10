# product service

Owner: Vijay. Node.js 22 + Express, reads the watch catalogue from its own PostgreSQL database (`product_db`).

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
src/server.js            the API routes
src/db.js                connection pool to product_db (settings from environment)
db/init/products.sql     creates the products table and loads the 8 starting watches
db/init/02-products.sh   runs products.sql as product_svc when product_db is first created
```

## Database

The table and starting data are created automatically **only the first time** `product_db` starts with an empty
volume. To start over with a fresh catalogue (this deletes all data in all three databases):

```bash
docker compose down -v
docker compose up -d --build
```

Look at the data:

```bash
docker compose exec product-db psql -U product_svc -d product_db -c "select id, name, price, stock from products"
```

## Config (environment)

| Variable | Default |
|---|---|
| PORT | 3002 |
| DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD | set by docker-compose.yml from `.env` |

## Run without Docker

Needs a reachable PostgreSQL with the table above. `npm install`, then
`DB_HOST=localhost DB_PORT=5434 DB_USER=product_svc DB_PASSWORD=... npm start`.
