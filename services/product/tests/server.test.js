// Unit tests for the product service routes. They import the Express app without
// starting a server or connecting to Postgres, so they run in CI with no database.
const request = require('supertest');

// Replace the real pg Pool with a fake, so no Postgres is needed.
jest.mock('../src/db', () => ({ query: jest.fn(), end: jest.fn() }));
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

// The product and stock routes are still TODO stubs (501). When you build them,
// mock ../src/db with jest.mock('../src/db') and turn these into real tests.
// See docs/api-contracts.md for the expected responses.
describe('product routes (not built yet)', () => {
  test.each([
    ['get', '/api/products'],
    ['get', '/api/products/abyss-300'],
    ['post', '/internal/stock/reserve'],
    ['post', '/internal/stock/release'],
  ])('%s %s answers 501 until implemented', async (method, path) => {
    const res = await request(app)[method](path);
    expect(res.status).toBe(501);
  });

  test.todo('GET /api/products returns all products, newest year first, price as a number');
  test.todo('GET /api/products?category=dive returns only dive watches');
  test.todo('GET /api/products/:id returns 404 {"error":"Product not found"} for an unknown id');
  test.todo('POST /internal/stock/reserve returns 409 when stock is too low');
});
