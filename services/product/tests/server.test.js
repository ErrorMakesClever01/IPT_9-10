// Unit tests for the product service routes. They import the Express app without
// starting a server or connecting to Postgres, so they run in CI with no database.
const request = require('supertest');

// Replace the real pg Pool with a fake, so no Postgres is needed.
jest.mock('../src/db', () => ({ query: jest.fn(), connect: jest.fn(), end: jest.fn() }));
const db = require('../src/db');
const app = require('../src/server');

beforeEach(() => jest.clearAllMocks());

describe('GET /health', () => {
  test('answers 200 when the database answers SELECT 1', async () => {
    db.query.mockResolvedValueOnce({ rows: [{ '?column?': 1 }] });
    const res = await request(app).get('/health');
    expect(res.status).toBe(200);
    expect(res.headers['content-type']).toMatch(/json/);
    expect(res.body).toEqual({ service: 'product', status: 'ok', db: 'ok' });
    expect(db.query).toHaveBeenCalledWith('SELECT 1');
  });

  test('answers 503 when the database is down', async () => {
    jest.spyOn(console, 'error').mockImplementation(() => {});
    db.query.mockRejectedValueOnce(new Error('connect ECONNREFUSED'));
    const res = await request(app).get('/health');
    expect(res.status).toBe(503);
    expect(res.body).toEqual({ service: 'product', status: 'error', db: 'down' });
    console.error.mockRestore();
  });
});

describe('unknown routes', () => {
  test('answer 404 JSON with the path', async () => {
    const res = await request(app).get('/api/nope');
    expect(res.status).toBe(404);
    expect(res.body).toEqual({ error: 'Not found', path: '/api/nope' });
  });
});

// Two rows shaped like what pg returns: price is a STRING, exactly as Postgres numeric comes back.
const ROWS = [
  { id: 'abyss-300', name: 'Abyss 300', category: 'dive', price: '640.00', size: '41 mm', stock: 24, year: 2026,
    movement: 'Automatic, 42 h reserve', water: '300 m', tagline: 'A blue-dial diver.', notes: ['Screw-down crown'],
    img: '1606387318469-bada9b642157' },
  { id: 'field-38', name: 'Field 38', category: 'field', price: '340.00', size: '38 mm', stock: 55, year: 2025,
    movement: 'Hand-wound, 60 h reserve', water: '100 m', tagline: 'A matte black tool watch.', notes: [],
    img: '1594619231897-7609cd81cdbe' },
];

describe('version header', () => {
  const before = process.env.APP_VERSION;
  afterEach(() => {
    if (before === undefined) delete process.env.APP_VERSION; else process.env.APP_VERSION = before;
  });

  test('every answer shows the version of the image, also a 404', async () => {
    process.env.APP_VERSION = 'v15-abc1234';
    const res = await request(app).get('/no-such-page');
    expect(res.status).toBe(404);
    expect(res.headers['x-product-version']).toBe('v15-abc1234');
  });

  test('shows "dev" when no version was set', async () => {
    delete process.env.APP_VERSION;
    const res = await request(app).get('/no-such-page');
    expect(res.headers['x-product-version']).toBe('dev');
  });
});

// TODO 3: the list route. The fake db returns ROWS; we check the response AND the SQL that was sent.
describe('GET /api/products', () => {
  test('returns all products, newest year first, price as a number', async () => {
    db.query.mockResolvedValueOnce({ rows: ROWS });
    const res = await request(app).get('/api/products');
    expect(res.status).toBe(200);
    expect(res.headers['content-type']).toMatch(/json/);
    expect(res.body.map((p) => p.id)).toEqual(['abyss-300', 'field-38']);
    expect(res.body[0].price).toBe(640); // "640.00" -> 640
    expect(typeof res.body[1].price).toBe('number');
    // The sort is done by Postgres, so check the SQL asks for it, with no filter and no parameters.
    const [sql, params] = db.query.mock.calls[0];
    expect(sql).toMatch(/ORDER BY year DESC/);
    expect(sql).not.toMatch(/WHERE/);
    expect(params).toEqual([]);
  });

  test('?category=dive returns only dive watches, using a $1 parameter', async () => {
    db.query.mockResolvedValueOnce({ rows: [ROWS[0]] });
    const res = await request(app).get('/api/products?category=dive');
    expect(res.status).toBe(200);
    expect(res.body).toHaveLength(1);
    expect(res.body[0].category).toBe('dive');
    const [sql, params] = db.query.mock.calls[0];
    expect(sql).toMatch(/WHERE category = \$1/);
    expect(sql).not.toMatch(/dive/); // the value travels as a parameter, never inside the SQL text
    expect(params).toEqual(['dive']);
  });

  test('returns [] when nothing matches', async () => {
    db.query.mockResolvedValueOnce({ rows: [] });
    const res = await request(app).get('/api/products?category=limited');
    expect(res.status).toBe(200);
    expect(res.body).toEqual([]);
  });

  test('answers 400 for an unknown category without touching the database', async () => {
    const res = await request(app).get('/api/products?category=pocket');
    expect(res.status).toBe(400);
    expect(res.body).toEqual({ error: 'Unknown category' });
    expect(db.query).not.toHaveBeenCalled();
  });

  test('answers 500 JSON when the database fails', async () => {
    jest.spyOn(console, 'error').mockImplementation(() => {});
    db.query.mockRejectedValueOnce(new Error('connect ECONNREFUSED'));
    const res = await request(app).get('/api/products');
    expect(res.status).toBe(500);
    expect(res.body).toEqual({ error: 'Internal error' });
    console.error.mockRestore();
  });
});

// TODO 4: the detail route.
describe('GET /api/products/:id', () => {
  test('returns one product with price as a number', async () => {
    db.query.mockResolvedValueOnce({ rows: [ROWS[0]] });
    const res = await request(app).get('/api/products/abyss-300');
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ ...ROWS[0], price: 640 });
    const [sql, params] = db.query.mock.calls[0];
    expect(sql).toMatch(/WHERE id = \$1/);
    expect(params).toEqual(['abyss-300']);
  });

  test('returns 404 {"error":"Product not found"} for an unknown id', async () => {
    db.query.mockResolvedValueOnce({ rows: [] });
    const res = await request(app).get('/api/products/no-such-watch');
    expect(res.status).toBe(404);
    expect(res.body).toEqual({ error: 'Product not found' });
  });

  test('passes a malicious id as a parameter, not as SQL', async () => {
    db.query.mockResolvedValueOnce({ rows: [] });
    const evil = "x' OR '1'='1";
    const res = await request(app).get('/api/products/' + encodeURIComponent(evil));
    expect(res.status).toBe(404);
    const [sql, params] = db.query.mock.calls[0];
    expect(sql).not.toContain(evil);
    expect(params).toEqual([evil]);
  });

  test('answers 500 JSON when the database fails', async () => {
    jest.spyOn(console, 'error').mockImplementation(() => {});
    db.query.mockRejectedValueOnce(new Error('connect ECONNREFUSED'));
    const res = await request(app).get('/api/products/abyss-300');
    expect(res.status).toBe(500);
    expect(res.body).toEqual({ error: 'Internal error' });
    console.error.mockRestore();
  });
});

// Stock routes used by the order service. db.connect() gives a fake client whose query() answers in order.
describe('stock routes', () => {
  const fakeClient = (...answers) => {
    const c = { query: jest.fn(), release: jest.fn() };
    answers.forEach((a) => c.query.mockResolvedValueOnce(a));
    db.connect.mockResolvedValueOnce(c);
    return c;
  };

  test('reserve answers 400 for invalid items', async () => {
    const res = await request(app).post('/internal/stock/reserve').send({ items: [{ productId: 'x', qty: 0 }] });
    expect(res.status).toBe(400);
  });

  test('reserve takes the stock and returns names and prices', async () => {
    const c = fakeClient({}, { rows: [{ id: 'abyss-300', name: 'Abyss 300', price: '640.00' }] }, {});
    const res = await request(app).post('/internal/stock/reserve').send({ items: [{ productId: 'abyss-300', qty: 2 }] });
    expect(res.status).toBe(200);
    expect(res.body).toEqual([{ productId: 'abyss-300', name: 'Abyss 300', price: 640, qty: 2 }]);
    expect(c.query).toHaveBeenLastCalledWith('COMMIT');
    expect(c.release).toHaveBeenCalled();
  });

  test('reserve answers 409 and rolls back when stock is too low', async () => {
    const c = fakeClient({}, { rows: [] }, {}, { rows: [{ name: 'Abyss 300' }] });
    const res = await request(app).post('/internal/stock/reserve').send({ items: [{ productId: 'abyss-300', qty: 99 }] });
    expect(res.status).toBe(409);
    expect(res.body).toEqual({ error: 'Not enough stock for Abyss 300' });
    expect(c.query).toHaveBeenCalledWith('ROLLBACK');
  });

  test('release gives the stock back', async () => {
    db.query.mockResolvedValueOnce({ rows: [] });
    const res = await request(app).post('/internal/stock/release').send({ items: [{ productId: 'abyss-300', qty: 2 }] });
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ released: 1 });
  });
});

describe('GET /metrics', () => {
  test('answers 200 with Prometheus metrics, including the request counter', async () => {
    db.query.mockResolvedValueOnce({ rows: [{ '?column?': 1 }] });
    await request(app).get('/health');
    const res = await request(app).get('/metrics');
    expect(res.status).toBe(200);
    expect(res.headers['content-type']).toMatch(/text\/plain/);
    expect(res.text).toContain('process_cpu_user_seconds_total');
    expect(res.text).toMatch(/http_requests_total\{[^}]*route="\/health"[^}]*\} 1/);
  });
});
