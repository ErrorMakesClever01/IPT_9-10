
const express = require('express');
const db = require('./db');
const bcrypt = require('bcryptjs');

const app = express();
app.use(express.json());

const PORT = Number(process.env.PORT) || 3001;
const SERVICE = 'user';

// Health check - verifies database connection
app.get('/health', async (req, res) => {
  try {
    await db.query('SELECT 1');

    res.json({
      service: SERVICE,
      status: 'ok',
      db: 'connected'
    });
  } catch (error) {
    console.error('Database health check failed:', error.message);

    res.status(503).json({
      service: SERVICE,
      status: 'error',
      db: 'not connected'
    });
  }
});

// Register a new user
app.post('/api/users/register', async (req, res) => {
  try {
    const { name, email, password, address, city } = req.body;

    // Validate required fields
    if (
      typeof name !== 'string' || !name.trim() ||
      typeof email !== 'string' || !email.trim() ||
      typeof password !== 'string' || !password
    ) {
      return res.status(400).json({
        error: 'Name, email and password are required'
      });
    }

    // Validate optional fields
    if (
      (address !== undefined && address !== null && typeof address !== 'string') ||
      (city !== undefined && city !== null && typeof city !== 'string')
    ) {
      return res.status(400).json({
        error: 'Address and city must be text'
      });
    }

    // Convert email to lowercase
    const normalizedEmail = email.trim().toLowerCase();

    // Validate email format
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail)) {
      return res.status(400).json({
        error: 'Please provide a valid email'
      });
    }

    // Hash the password before storing it
    const passwordHash = await bcrypt.hash(password, 10);

    // Insert user details into database
    const result = await db.query(
      `INSERT INTO users (name, email, password_hash, address, city)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING id, name, email, address, city`,
      [
        name.trim(),
        normalizedEmail,
        passwordHash,
        address?.trim() || null,
        city?.trim() || null
      ]
    );

    return res.status(201).json(result.rows[0]);

  } catch (error) {
    // Handle duplicate email
    if (error.code === '23505') {
      return res.status(409).json({
        error: 'That email already has an account'
      });
    }

    console.error('Registration error:', error.message);

    return res.status(500).json({
      error: 'Unable to register user'
    });
  }
});

// POST /api/users/login
app.post('/api/users/login', async (req, res) => {
  try {
    const { email, password } = req.body;

    // Check required fields
    if (
      typeof email !== 'string' || !email.trim() ||
      typeof password !== 'string' || !password
    ) {
      return res.status(400).json({
        error: 'Email and password are required'
      });
    }

    const normalizedEmail = email.trim().toLowerCase();

    // Find user in database
    const result = await db.query(
      'SELECT id, name, email, password_hash, address, city FROM users WHERE email = $1',
      [normalizedEmail]
    );

    const user = result.rows[0];

    // Check email and password
    if (!user || !(await bcrypt.compare(password, user.password_hash))) {
      return res.status(401).json({
        error: 'Wrong email or password'
      });
    }

    // Return user details without password hash
    const { password_hash, ...safeUser } = user;

    return res.status(200).json(safeUser);

  } catch (error) {
    console.error('Login error:', error.message);

    return res.status(500).json({
      error: 'Unable to login'
    });
  }
});

// GET /internal/users/:id
app.get('/internal/users/:id', async (req, res) => {
  try {
    const userId = req.params.id;

    // Check whether ID is a valid positive number
    if (!/^[1-9]\d*$/.test(userId) || !Number.isSafeInteger(Number(userId))) {
      return res.status(400).json({
        error: 'Invalid user ID'
      });
    }

    // Find user in database
    const result = await db.query(
      'SELECT id, name, email, address, city FROM users WHERE id = $1',
      [userId]
    );

    // Check whether user exists
    if (result.rows.length === 0) {
      return res.status(404).json({
        error: 'User not found'
      });
    }

    return res.status(200).json(result.rows[0]);

  } catch (error) {
    console.error('User lookup error:', error.message);

    return res.status(500).json({
      error: 'Unable to retrieve user'
    });
  }
});

// Handle unknown routes
app.use((req, res) => {
  res.status(404).json({
    error: 'Not found',
    path: req.path
  });
});

// Start the server
const server = app.listen(PORT, () => {
  console.log(`${SERVICE} service listening on ${PORT}`);
});

// Graceful shutdown
for (const sig of ['SIGTERM', 'SIGINT']) {
  process.on(sig, () => {
    console.log(`${sig} received. Shutting down ${SERVICE} service...`);

    server.close(async () => {
      try {
        await db.end();
        console.log('Database connection pool closed.');
      } catch (error) {
        console.error('Database shutdown error:', error.message);
      } finally {
        process.exit(0);
      }
    });
  });
}
