/*
 * STRATA API layer.
 *
 * Every call goes to /api/... first (nginx routes it to the user, product or
 * order service). Until those services exist the call fails, and we fall back
 * to the mock data below so the frontend works on its own. When your teammates
 * deploy their services, nothing here needs to change.
 *
 * Contract used (keep docs/api-contracts.md in sync):
 *   GET  /api/products               -> Product[]
 *   GET  /api/products/:id           -> Product
 *   POST /api/users/register  {name,email,password,address,city} -> {id,name,email,address,city}
 *   POST /api/users/login     {email,password}      -> {id,name,email,address,city}
 *   POST /api/orders          {userId, items:[{productId,qty}], shipping:{name,address,city}} -> Order
 *   GET  /api/orders?userId=  -> Order[]
 */
(function () {
  const IMG = (id, w = 1200) =>
    `https://images.unsplash.com/photo-${id}?auto=format&fit=crop&w=${w}&q=80`;

  const MOCK_PRODUCTS = [
    { id: 'abyss-300', name: 'Abyss 300', category: 'dive', price: 640, size: '41 mm', stock: 24, year: 2026,
      movement: 'Automatic, 42 h reserve', water: '300 m',
      tagline: 'A blue-dial diver with a steel bracelet, built for long days in the water.',
      notes: ['Ceramic unidirectional bezel', 'Sapphire crystal, AR coated', 'Screw-down crown'],
      img: '1606387318469-bada9b642157' },
    { id: 'meridian-chrono', name: 'Meridian Chrono', category: 'chrono', price: 820, size: '42 mm', stock: 18, year: 2026,
      movement: 'Mecha-quartz chronograph', water: '100 m',
      tagline: 'Three registers, one steel bracelet, zero fuss.',
      notes: ['1/5 second chronograph', 'Tachymeter scale', 'Brushed and polished links'],
      img: '1677086522121-f6702cdbf07b' },
    { id: 'nord-dress', name: 'Nord Dress', category: 'dress', price: 390, size: '38 mm', stock: 40, year: 2025,
      movement: 'Swiss quartz', water: '50 m',
      tagline: 'A slim white dial on a striped strap. Quiet on purpose.',
      notes: ['6.8 mm thin case', 'Domed crystal', 'Woven nylon strap'],
      img: '1601776439841-4238740bf71b' },
    { id: 'ember-gmt', name: 'Ember GMT', category: 'dive', price: 760, size: '40 mm', stock: 9, year: 2026,
      movement: 'Automatic GMT, 48 h reserve', water: '200 m',
      tagline: 'A second time zone on a steel bracelet, for the long way home.',
      notes: ['24-hour GMT hand', 'Sunburst dial', 'Brushed steel bracelet'],
      img: '1621547001131-92acc73e39ad' },
    { id: 'field-38', name: 'Field 38', category: 'field', price: 340, size: '38 mm', stock: 55, year: 2025,
      movement: 'Hand-wound, 60 h reserve', water: '100 m',
      tagline: 'A matte black tool watch on tan leather, happy on a mountain or a desk.',
      notes: ['Matte black dial', 'Lume on hands and indices', 'Tan leather strap'],
      img: '1594619231897-7609cd81cdbe' },
    { id: 'sahara-40', name: 'Sahara 40', category: 'dress', price: 450, size: '40 mm', stock: 14, year: 2025,
      movement: 'Automatic, 40 h reserve', water: '50 m',
      tagline: 'A deep blue dial on tan leather, made for weekends.',
      notes: ['Sunray blue dial', 'Exhibition case back', 'Quick-release strap'],
      img: '1518131672697-613becd4fab5' },
    { id: 'pilot-flieger', name: 'Pilot Steel', category: 'field', price: 520, size: '42 mm', stock: 30, year: 2026,
      movement: 'Automatic, 42 h reserve', water: '100 m',
      tagline: 'A black dial and steel bracelet with nothing to slow you down.',
      notes: ['Anti-magnetic inner cage', 'Polished bezel', 'Steel bracelet'],
      img: '1597915489337-38741b220e53' },
    { id: 'aurum-limited', name: 'Aurum Limited', category: 'limited', price: 1490, size: '41 mm', stock: 5, year: 2026,
      movement: 'Automatic, 70 h reserve', water: '200 m',
      tagline: 'Gold case, midnight blue dial. 150 pieces, each numbered on the case back.',
      notes: ['Numbered edition of 150', 'Gold PVD case', 'Presentation box'],
      img: '1623998021661-dc7555b2213d' },
  ];

  const CATEGORIES = [
    { id: 'dive', label: 'Dive', img: '1612817159949-195b6eb9e31a' },
    { id: 'chrono', label: 'Chronograph', img: '1670177257750-9b47927f68eb' },
    { id: 'dress', label: 'Dress', img: '1620625515032-6ed0c1790c75' },
    { id: 'field', label: 'Field', img: '1760135480339-6563e23a9248' },
    { id: 'limited', label: 'Limited', img: '1618215650148-e8e61eae521c' },
    { id: 'all', label: 'All watches', img: '1542816340-4d3de5047cfd' },
  ];

  const store = {
    get(k, d) { try { return JSON.parse(localStorage.getItem('strata:' + k)) ?? d; } catch { return d; } },
    set(k, v) { localStorage.setItem('strata:' + k, JSON.stringify(v)); },
  };

  let mode = 'unknown'; // 'live' when the backend answers, 'mock' otherwise
  let productVersion = ''; // from the X-Product-Version header of GET /api/products; empty when the header is missing

  async function call(path, opts = {}) {
    const res = await fetch('/api' + path, {
      headers: { 'Content-Type': 'application/json' },
      ...opts,
      body: opts.body ? JSON.stringify(opts.body) : undefined,
    });
    const isJson = (res.headers.get('content-type') || '').includes('application/json');
    if (!isJson) throw new Error('backend not available');
    const data = await res.json();
    if (!res.ok) { const e = new Error(data.error || res.statusText); e.http = res.status; throw e; }
    mode = 'live';
    if (path === '/products') productVersion = res.headers.get('X-Product-Version') || '';
    return data;
  }

  // Run the real call; on network/backend failure (not on a 4xx from a real service) use the mock.
  async function withFallback(real, mock) {
    try { return await real(); }
    catch (e) { if (e.http) throw e; mode = 'mock'; return mock(); }
  }

  function mockStock() { return store.get('stock', {}); }
  function withStock(p) { const s = mockStock(); return { ...p, stock: s[p.id] ?? p.stock }; }

  const api = {
    IMG, CATEGORIES,
    get mode() { return mode; },
    get productVersion() { return productVersion; },

    async health() {
      try { const r = await fetch('/api/products', { method: 'GET' }); mode = (r.headers.get('content-type') || '').includes('json') && r.ok ? 'live' : 'mock'; }
      catch { mode = 'mock'; }
      return mode;
    },

    products: () => withFallback(() => call('/products'), () => MOCK_PRODUCTS.map(withStock)),

    product: (id) => withFallback(() => call('/products/' + encodeURIComponent(id)), () => {
      const p = MOCK_PRODUCTS.find((x) => x.id === id);
      if (!p) { const e = new Error('Product not found'); e.http = 404; throw e; }
      return withStock(p);
    }),

    register: (body) => withFallback(() => call('/users/register', { method: 'POST', body }), () => {
      const users = store.get('users', []);
      if (users.some((u) => u.email === body.email)) { const e = new Error('That email already has an account'); e.http = 409; throw e; }
      const user = { id: 'u_' + Date.now(), name: body.name, email: body.email, address: body.address, city: body.city, password: body.password };
      users.push(user); store.set('users', users);
      const { password, ...pub } = user; return pub;
    }),

    login: (body) => withFallback(() => call('/users/login', { method: 'POST', body }), () => {
      const u = store.get('users', []).find((x) => x.email === body.email && x.password === body.password);
      if (!u) { const e = new Error('Wrong email or password'); e.http = 401; throw e; }
      const { password, ...pub } = u; return pub;
    }),

    createOrder: (body) => withFallback(() => call('/orders', { method: 'POST', body }), () => {
      const stock = mockStock();
      const lines = body.items.map((it) => {
        const p = withStock(MOCK_PRODUCTS.find((x) => x.id === it.productId));
        if (!p || p.stock < it.qty) { const e = new Error(`Not enough stock for ${p ? p.name : it.productId}`); e.http = 409; throw e; }
        return { productId: p.id, name: p.name, qty: it.qty, price: p.price };
      });
      lines.forEach((l) => { const p = withStock(MOCK_PRODUCTS.find((x) => x.id === l.productId)); stock[l.productId] = p.stock - l.qty; });
      store.set('stock', stock);
      const order = {
        id: 'ST-' + Math.random().toString(36).slice(2, 8).toUpperCase(),
        userId: body.userId, items: lines, status: 'CONFIRMED',
        total: +lines.reduce((s, l) => s + l.qty * l.price, 0).toFixed(2),
        createdAt: new Date().toISOString(),
      };
      store.set('orders', [order, ...store.get('orders', [])]);
      return order;
    }),

    orders: (userId) => withFallback(() => call('/orders?userId=' + encodeURIComponent(userId)),
      () => store.get('orders', []).filter((o) => o.userId === userId)),

    store,
  };

  window.MunchrAPI = api;
})();
