# API contracts

One section per service. Keep this file in sync with the code and with the frontend's
expectations in `services/gateway/public/api.js`.

---

## Product service

| | |
|---|---|
| Owner | Vijay (Student 3) |
| Code | `services/product/src/server.js` |
| Port | `3002` (env `PORT`) |
| Database | `product_db`, table `products` (`services/product/db/init/products.sql`) |
| Reached from the browser via | gateway nginx: `location /api/products` -> `http://product:3002` |
| Reached by other services via | order service: `PRODUCT_SERVICE_URL` (default `http://product:3002`) |

### Current state of the code (Day 2)

Only `GET /health` returns real JSON today. Every other route is a stub that answers
**501 Not Implemented** with a plain-text body (`product service: TODO <what>`), so the website
keeps using its demo data. The contract below is the **target** behaviour defined by the TODO
comments in `server.js`, the service README, and what the frontend and order service expect.
Each endpoint lists what it returns now and what it must return when done.

| Method | Path | Called by | Returns today |
|---|---|---|---|
| GET | `/health` | Docker healthcheck, compose `depends_on` | 200 JSON (no DB check yet) |
| GET | `/api/products` | website (through gateway) | 501 text |
| GET | `/api/products?category=<c>` | website (through gateway) | 501 text |
| GET | `/api/products/:id` | website (through gateway) | 501 text |
| POST | `/internal/stock/reserve` | order service only | 501 text |
| POST | `/internal/stock/release` | order service only | 501 text |
| any | anything else | | 404 JSON |

All JSON responses use `Content-Type: application/json`. Error bodies are `{ "error": "<message>" }`.

### Product object

Shape returned by the read endpoints. Column names match the `products` table, minus
`created_at` / `updated_at`.

| Field | Type | Notes |
|---|---|---|
| `id` | string | primary key and URL slug, e.g. `abyss-300` |
| `name` | string | required |
| `category` | string | one of `dive`, `chrono`, `dress`, `field`, `limited` (DB CHECK) |
| `price` | number | `numeric(10,2)` in Postgres; `pg` returns it as a **string**, so convert with `Number()` |
| `size` | string \| null | case size, e.g. `41 mm` |
| `stock` | integer | `>= 0` (DB CHECK) |
| `year` | integer \| null | used for "newest first" sort |
| `movement` | string \| null | |
| `water` | string \| null | water resistance, e.g. `300 m` |
| `tagline` | string \| null | one-line description |
| `notes` | string[] | bullet points, defaults to `[]` |
| `img` | string \| null | Unsplash photo id; the site builds the URL |

```json
{
  "id": "abyss-300",
  "name": "Abyss 300",
  "category": "dive",
  "price": 640,
  "size": "41 mm",
  "stock": 24,
  "year": 2026,
  "movement": "Automatic, 42 h reserve",
  "water": "300 m",
  "tagline": "A blue-dial diver with a steel bracelet, built for long days in the water.",
  "notes": ["Ceramic unidirectional bezel", "Sapphire crystal, AR coated", "Screw-down crown"],
  "img": "1606387318469-bada9b642157"
}
```

---

### GET /health

Liveness and database check. Used by the Dockerfile `HEALTHCHECK`, the compose healthcheck,
and the `depends_on: condition: service_healthy` of the gateway and order service.

- Request body: none
- **Today:** always `200`
  ```json
  { "service": "product", "status": "ok", "db": "not connected yet" }
  ```
- **Target** (TODO 2: run `SELECT 1`):

| Status | When | Body |
|---|---|---|
| 200 | database answers | `{ "service": "product", "status": "ok", "db": "ok" }` |
| 503 | database unreachable | `{ "service": "product", "status": "error", "db": "down" }` |

---

### GET /api/products

List the catalogue, newest `year` first.

- Query parameters:
  - `category` (optional): `dive`, `chrono`, `dress`, `field` or `limited`
- Request body: none
- **Today:** `501`, `text/plain`, `product service: TODO list products`
- **Target** (TODO 3):

| Status | When | Body |
|---|---|---|
| 200 | always (empty array if nothing matches) | `Product[]` |
| 400 | `category` is not one of the five values (see gaps) | `{ "error": "Unknown category" }` |
| 500 | database error | `{ "error": "Internal error" }` |

Example: `GET /api/products?category=dress`

```json
[
  { "id": "nord-dress", "name": "Nord Dress", "category": "dress", "price": 390, "size": "38 mm",
    "stock": 40, "year": 2025, "movement": "Swiss quartz", "water": "50 m",
    "tagline": "A slim white dial on a striped strap. Quiet on purpose.",
    "notes": ["6.8 mm thin case", "Domed crystal", "Woven nylon strap"],
    "img": "1601776439841-4238740bf71b" },
  { "id": "sahara-40", "name": "Sahara 40", "category": "dress", "price": 450, "size": "40 mm",
    "stock": 14, "year": 2025, "movement": "Automatic, 40 h reserve", "water": "50 m",
    "tagline": "A deep blue dial on tan leather, made for weekends.",
    "notes": ["Sunray blue dial", "Exhibition case back", "Quick-release strap"],
    "img": "1518131672697-613becd4fab5" }
]
```

---

### GET /api/products/:id

One product by its slug.

- Path parameter: `id` (string, e.g. `abyss-300`). Query with `WHERE id = $1`, never string concatenation.
- Request body: none
- **Today:** `501`, `text/plain`, `product service: TODO get one product`
- **Target** (TODO 4):

| Status | When | Body |
|---|---|---|
| 200 | found | `Product` (example above) |
| 404 | no row with that id | `{ "error": "Product not found" }` |
| 500 | database error | `{ "error": "Internal error" }` |

The website relies on the exact 404 body: `api.js` shows `data.error` to the user.

---

### POST /internal/stock/reserve

Internal only, called by the order service while placing an order. Not routed by the gateway
(nginx only forwards `/api/products`), so browsers cannot reach it.

Request body:

```json
{ "items": [ { "productId": "abyss-300", "qty": 2 }, { "productId": "field-38", "qty": 1 } ] }
```

Behaviour: in **one transaction**, for each item run
`UPDATE products SET stock = stock - $qty WHERE id = $id AND stock >= $qty`.
If any item updates 0 rows, `ROLLBACK`.

- **Today:** `501`, `text/plain`, `product service: TODO reserve stock`
- **Target** (TODO 5):

| Status | When | Body |
|---|---|---|
| 200 | all items reserved | array below |
| 400 | body invalid (see gaps) | `{ "error": "<what is wrong>" }` |
| 404 | a `productId` does not exist (see gaps) | `{ "error": "Product not found: <id>" }` |
| 409 | not enough stock for an item | `{ "error": "Not enough stock for <name>" }` |
| 500 | database error | `{ "error": "Internal error" }` |

200 response (price is the price at reservation time, the order service stores it on the order line):

```json
[
  { "productId": "abyss-300", "name": "Abyss 300", "price": 640, "qty": 2 },
  { "productId": "field-38",  "name": "Field 38",  "price": 340, "qty": 1 }
]
```

409 example:

```json
{ "error": "Not enough stock for Aurum Limited" }
```

---

### POST /internal/stock/release

Internal only. Gives reserved stock back, used by the order service when saving the order fails
after a successful reserve.

Request body: same as reserve.

```json
{ "items": [ { "productId": "abyss-300", "qty": 2 } ] }
```

Behaviour: in one transaction, `UPDATE products SET stock = stock + $qty WHERE id = $id`.

- **Today:** `501`, `text/plain`, `product service: TODO release stock`
- **Target:**

| Status | When | Body |
|---|---|---|
| 200 | stock returned | `{ "released": [ { "productId": "abyss-300", "qty": 2 } ] }` (see gaps) |
| 400 | body invalid | `{ "error": "<what is wrong>" }` |
| 500 | database error | `{ "error": "Internal error" }` |

---

### Unknown routes

Any other method or path: `404`

```json
{ "error": "Not found", "path": "/api/whatever" }
```

---

### Gaps and open questions

Found while reading the code. None of these are decided by the TODO comments, so agree them
with the team (especially the order service owner) before building.

1. **Everything except `/health` is a 501 stub.** The site runs on demo data until TODO 1 to 5 are built.
2. **`/health` never reports a DB failure yet.** It always returns 200, so `service_healthy` in
   compose is true even if `product_db` is down. TODO 2 fixes this; the 503 body shape is not specified anywhere.
3. **No validation of `?category`.** The TODO only says "optional filter". An unknown value would
   just return `[]`. Proposed: return 400 for values outside the five allowed categories.
4. **`price` comes back from `pg` as a string** (`"640.00"`). Must be converted with `Number()`,
   or the website's sorting and totals break.
5. **Reserve/release have no input validation specified.** Nothing says what happens when `items`
   is missing or empty, `qty` is 0, negative or not an integer, or a `productId` is repeated.
   Proposed: 400 for a missing/empty `items` array or any `qty` that is not a positive integer.
   A negative `qty` on reserve would *increase* stock, so this check matters.
6. **Unknown `productId` on reserve gives the same 409 as "not enough stock".** The `UPDATE ... WHERE id = $1 AND stock >= $2`
   matches 0 rows in both cases, and there is no name to put in the message. Proposed: look the
   product up first and answer 404 `Product not found: <id>`.
7. **Release has no specified response body or error cases.** An unknown `productId` would silently update 0 rows.
8. **No auth on `/internal/*`.** It is hidden from the browser only because nginx does not route it.
   Anything on the Docker network can call it. Acceptable for this project, but worth noting.
9. **Malformed JSON bodies** are rejected by `express.json()` with Express's default HTML 400 page,
   not a JSON error. Add an error handler if JSON errors are wanted everywhere.
10. **No 500 handler.** A thrown DB error in an async route would currently crash or hang the request;
    each route needs `try/catch` (or an error middleware) to return `{ "error": "Internal error" }`.
11. **Node version mismatch.** `package.json` says `"node": ">=22"` and the README asks for
    `node:22-alpine`, but the committed `Dockerfile` uses `node:20-alpine`.
