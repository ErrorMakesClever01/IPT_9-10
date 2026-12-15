// STRATA order service: starter with a health check only.
// Real endpoints are listed in ../README.md.
const express = require('express');

const app = express();
app.use(express.json());

const PORT = Number(process.env.PORT) || 3003;
const SERVICE = 'order';

app.get('/health', (req, res) => {
  res.json({ service: SERVICE, status: 'ok', db: process.env.DB_HOST ? 'configured' : 'not configured' });
});

// Anything not built yet answers 501 in plain text. The website treats a non-JSON
// answer as "backend not available" and keeps using its demo data.
app.use((req, res) => {
  res.status(501).type('text').send(`${SERVICE} service: ${req.path} is not implemented yet`);
});

const server = app.listen(PORT, () => console.log(`${SERVICE} service listening on ${PORT}`));

// Let docker stop the container cleanly.
for (const sig of ['SIGTERM', 'SIGINT']) {
  process.on(sig, () => server.close(() => process.exit(0)));
}
