/* STRATA storefront: hash router, bag, checkout, and GSAP + Lenis scroll motion. */
(function () {
  const api = window.MunchrAPI;
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const app = $('#app');
  const IMG = api.IMG;
  // responsive image attrs: the browser picks the smallest file that fills the slot, so less to decode while scrolling
  const SRC = (id, widths, sizes) =>
    `src="${IMG(id, widths[1] || widths[0])}" srcset="${widths.map((w) => `${IMG(id, w)} ${w}w`).join(', ')}" sizes="${sizes}" decoding="async"`;
  const money = (n) => '$' + Number(n).toLocaleString('en-US', { minimumFractionDigits: 0, maximumFractionDigits: 2 });
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const hasGsap = !!(window.gsap && window.ScrollTrigger);
  const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const animate = hasGsap && !reduced;
  // hide animated elements until their start state is set, so nothing flashes then jumps
  if (animate) document.documentElement.classList.add('motion');
  const catLabel = (id) => (api.CATEGORIES.find((c) => c.id === id) || { label: id }).label;

  /* ---------------- state ---------------- */
  let cart = api.store.get('cart', []);           // [{id, qty}]
  let user = api.store.get('user', null);         // {id, name, email, address, city}
  let products = [];
  const saveCart = () => { api.store.set('cart', cart); renderBag(); };
  const setUser = (u) => { user = u; api.store.set('user', u); };

  /* ---------------- smooth scroll ---------------- */
  let lenis = null;
  if (animate) {
    gsap.registerPlugin(ScrollTrigger);
    if (window.Lenis) {
      lenis = new Lenis({ lerp: 0.1 });
      lenis.on('scroll', ScrollTrigger.update);
      gsap.ticker.add((t) => lenis.raf(t * 1000));
      gsap.ticker.lagSmoothing(0);
    }
  }
  const scrollTop = () => { window.scrollTo(0, 0); lenis?.scrollTo(0, { immediate: true, force: true }); };

  /* ---------------- shared bits ---------------- */
  // fade images in once decoded, with a shimmer on their frame while they load
  function watchImgs(root) {
    $$('img', root).forEach((img) => {
      if (img.complete && img.naturalWidth) return;
      img.classList.add('js-fade'); img.parentElement.classList.add('is-loading');
      const done = () => { img.classList.add('is-loaded'); img.parentElement.classList.remove('is-loading'); };
      img.addEventListener('load', done, { once: true }); img.addEventListener('error', done, { once: true });
    });
  }

  // shop search + sort, kept while moving between categories
  const shopState = { q: '', sort: 'featured' };
  const SORTS = [['featured', 'Featured'], ['price-asc', 'Price: low to high'], ['price-desc', 'Price: high to low'], ['newest', 'Newest'], ['name', 'Name A–Z']];
  function shopFilter(base) {
    const q = shopState.q.trim().toLowerCase();
    let list = q ? base.filter((p) => [p.name, p.tagline, catLabel(p.category), p.movement, p.size].join(' ').toLowerCase().includes(q)) : [...base];
    const by = { 'price-asc': (a, b) => a.price - b.price, 'price-desc': (a, b) => b.price - a.price,
      newest: (a, b) => (b.year || 0) - (a.year || 0), name: (a, b) => a.name.localeCompare(b.name) }[shopState.sort];
    if (by) list.sort(by);
    return list;
  }
  const countLabel = (n) => `${n} watch${n === 1 ? '' : 'es'}`;
  const gridHtml = (list) => list.map((p) => card(p)).join('') ||
    `<div class="shop-empty"><p class="lede muted">No watches match “${esc(shopState.q)}”.</p><button class="btn-arrow" id="shopReset"><span>Clear search</span><i aria-hidden="true">→</i></button></div>`;

  const btnArrow = (href, label) => `<a href="${href}" class="btn-arrow"><span>${label}</span><i aria-hidden="true">→</i></a>`;

  function card(p, { big = false } = {}) {
    const low = p.stock > 0 && p.stock <= 10;
    return `
      <article class="card" data-fade>
        <a href="#/product/${p.id}" class="card-link">
          <div class="card-img pack" data-clip>
            ${p.stock === 0 ? '<span class="card-tag mono">Sold out</span>' : low ? `<span class="card-tag mono">Only ${p.stock} left</span>` : ''}
            <img ${big ? SRC(p.img, [600, 900, 1400], '(max-width: 900px) 100vw, 50vw') : SRC(p.img, [500, 800, 1200], '(max-width: 560px) 100vw, (max-width: 900px) 50vw, 33vw')} alt="${esc(p.name)} watch" loading="lazy" data-parallax />
          </div>
          <div class="card-meta mono"><span>${esc(catLabel(p.category))}</span><span>${p.year || ''}</span><span>${esc(p.size || '')}</span></div>
          <h3 class="h3">${esc(p.name)}</h3>
        </a>
        <button class="qv-btn mono" data-qv="${p.id}" aria-label="Quick view: ${esc(p.name)}">Quick view</button>
        <div class="price-row"><span class="mono">${money(p.price)}</span>
          ${p.stock > 0 ? `<button class="add-btn mono" data-add="${p.id}">Add to bag</button>` : '<span class="mono muted">Sold out</span>'}
        </div>
      </article>`;
  }

  function tile(c) {
    const href = c.id === 'all' ? '#/shop' : '#/shop/' + c.id;
    return `<a href="${href}" class="tile" data-fade>
      <div class="tile-img" data-clip><img ${SRC(c.img, [400, 700, 1000], '(max-width: 900px) 50vw, 33vw')} alt="${esc(c.label)} watches" loading="lazy" /></div>
      <span class="mono">${esc(c.label)}</span></a>`;
  }

  /* ---------------- views ---------------- */
  const views = {
    async home() {
      const featured = ['abyss-300', 'nord-dress', 'meridian-chrono', 'aurum-limited'].map((id) => products.find((p) => p.id === id)).filter(Boolean);
      const lim = products.find((p) => p.id === 'aurum-limited');
      return `
      <section class="hero">
        <div class="hero-media"><img ${SRC('1495856458515-0637185db551', [1200, 1800, 2400], '100vw')} alt="" fetchpriority="high" data-hero-img /></div>
        <div class="hero-inner">
          ${lim ? `<a href="#/product/${lim.id}" class="drop-chip" data-hero-chip>
            <img src="${IMG(lim.img, 200)}" alt="" />
            <span class="mono">New release · ${esc(lim.name)}</span><span class="arrow" aria-hidden="true">⟶</span></a>` : '<span></span>'}
          <h1 class="h1" data-lines data-hero-title>Built to<br />be worn</h1>
        </div>
      </section>
      <section class="intro on-dark">
        <p class="lede" data-lines>STRATA builds independent watches in small, numbered batches. Every piece is assembled by hand, tested for 21 days, and made to take a knock, a swim and the next twenty years.</p>
        ${btnArrow('#/about', 'Our story')}
      </section>

      <section class="sec">
        <div class="sec-head"><h2 class="h2" data-lines>The collection</h2>
          <a href="#/shop" class="more"><span>View all</span><i aria-hidden="true">→</i></a></div>
        <div class="grid-2">${featured.map((p) => card(p, { big: true })).join('')}</div>
      </section>

      <section class="statement"><p data-lines>Four movements. Six case sizes. Zero shortcuts between the bench and your wrist.</p></section>

      <div class="marquee" aria-hidden="true"><div class="marquee-track" data-marquee>
        ${'<span>Dive</span><span>Chronograph</span><span>Dress</span><span>Field</span>'.repeat(3)}
      </div></div>

      <section class="sec">
        <div class="sec-head"><h2 class="h2" data-lines>Shop by type</h2></div>
        <div class="grid-3">${api.CATEGORIES.map(tile).join('')}</div>
      </section>

      <section class="sec">
        <div class="split">
          <div class="split-media" data-split-media>
            <img ${SRC('1612817159949-195b6eb9e31a', [800, 1200, 1600], '(max-width: 900px) 100vw, 50vw')} alt="" />
            <img ${SRC('1766595898967-22c61e0be796', [800, 1200, 1600], '(max-width: 900px) 100vw, 50vw')} alt="" style="opacity:0" />
            <img ${SRC('1670177257750-9b47927f68eb', [800, 1200, 1600], '(max-width: 900px) 100vw, 50vw')} alt="" style="opacity:0" />
          </div>
          <div class="split-text">
            <h2 class="h2" data-lines>From the bench to your wrist</h2>
            <ol class="steps">
              <li data-step="0"><span class="mono">01</span><div><h3 class="h3">Assembled by hand</h3><p>One watchmaker builds each STRATA from start to finish and signs the case back.</p></div></li>
              <li data-step="1"><span class="mono">02</span><div><h3 class="h3">Tested for 21 days</h3><p>Timing in six positions, a pressure test and a week on a winder before it ships.</p></div></li>
              <li data-step="2"><span class="mono">03</span><div><h3 class="h3">Serviced for life</h3><p>Send it back any time. We clean, regulate and pressure test it at cost.</p></div></li>
            </ol>
            ${btnArrow('#/shop', 'Find your watch')}
          </div>
        </div>
      </section>
      <div style="height:clamp(80px,12vh,140px)"></div>`;
    },

    async shop(cat) {
      const list = shopFilter(cat ? products.filter((p) => p.category === cat) : products);
      const chips = [{ id: '', label: 'All' }, ...api.CATEGORIES.filter((c) => c.id !== 'all')]
        .map((c) => `<a href="#/shop${c.id ? '/' + c.id : ''}" aria-current="${(cat || '') === c.id}" class="mono">${c.label}</a>`).join('');
      return `
      <section class="page-top">
        <span class="mono" id="shopCount" aria-live="polite">${countLabel(list.length)}</span>
        <h1 class="h1" data-lines>${cat ? esc(catLabel(cat)) : 'All watches'}</h1>
        <div class="shop-bar">
          <nav class="filters" aria-label="Filter by type">${chips}</nav>
          <div class="shop-tools">
            <label class="search">
              <svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="10.5" cy="10.5" r="6.5"/><path d="M15.5 15.5 21 21"/></svg>
              <input id="shopSearch" type="search" placeholder="Search watches" value="${esc(shopState.q)}" aria-label="Search watches" autocomplete="off" />
              <kbd class="mono" aria-hidden="true">/</kbd>
            </label>
            <label class="sort mono"><span>Sort</span>
              <select id="shopSort" aria-label="Sort watches">${SORTS.map(([v, l]) => `<option value="${v}" ${shopState.sort === v ? 'selected' : ''}>${l}</option>`).join('')}</select>
            </label>
          </div>
        </div>
      </section>
      <div class="grid-2 grid-shop" id="shopGrid" data-cat="${esc(cat || '')}">${gridHtml(list)}</div>
      <div style="height:140px"></div>`;
    },

    async product(id) {
      let p;
      try { p = await api.product(id); } catch { return views.notFound(); }
      const pct = Math.max(4, Math.min(100, (p.stock / 60) * 100));
      return `
      <section class="pdp">
        <div class="pdp-media"><img ${SRC(p.img, [800, 1200, 1800], '(max-width: 900px) 100vw, 50vw')} alt="${esc(p.name)} watch" data-pdp-img /></div>
        <div class="pdp-info">
          <span class="mono"><a href="#/shop/${p.category}">${esc(catLabel(p.category))}</a> / ${p.year || ''}</span>
          <h1 class="h1" data-lines>${esc(p.name)}</h1>
          <p class="lede" data-fade>${esc(p.tagline)}</p>
          <div class="pdp-meta" data-fade>
            <div><span class="mono muted">Price</span><b>${money(p.price)}</b></div>
            <div><span class="mono muted">Case</span><b>${esc(p.size)}</b></div>
            <div><span class="mono muted">Movement</span><b>${esc(p.movement || '')}</b></div>
            <div><span class="mono muted">Water resistance</span><b>${esc(p.water || '')}</b></div>
          </div>
          <div data-fade>
            <div class="price-row mono" style="margin-bottom:10px"><span>${p.stock > 0 ? (p.stock <= 10 ? `Only ${p.stock} left` : 'In stock') : 'Sold out'}</span><span>${p.stock} pcs</span></div>
            <div class="stock-bar"><i style="width:${pct}%"></i></div>
          </div>
          <div class="buy-row" data-fade>
            <div class="qty"><button data-q="-1" aria-label="Less">−</button><output id="qty">1</output><button data-q="1" aria-label="More">+</button></div>
            <button class="btn-solid" data-add-qty="${p.id}" ${p.stock === 0 ? 'disabled' : ''}>${p.stock === 0 ? 'Sold out' : 'Add to bag'}</button>
          </div>
          <ul class="notes" data-fade>${(p.notes || []).map((n) => `<li>${esc(n)}</li>`).join('')}</ul>
          <p class="mono muted" data-fade>Free shipping · 30-day returns · 5-year warranty</p>
        </div>
      </section>`;
    },

    async checkout() {
      if (!user) { location.hash = '#/login?next=checkout'; return null; }
      const lines = cartLines();
      if (!lines.length) return `<section class="narrow"><h1 class="h1" data-lines>Your bag is empty</h1>${btnArrow('#/shop', 'Shop watches')}</section>`;
      const total = lines.reduce((s, l) => s + l.qty * l.p.price, 0);
      return `
      <section class="narrow">
        <span class="mono">Checkout · signed in as ${esc(user.email)}</span>
        <h1 class="h1" data-lines>Checkout</h1>
        <div class="summary" data-fade>
          ${lines.map((l) => `<div><span>${esc(l.p.name)} × ${l.qty}</span><span class="mono">${money(l.qty * l.p.price)}</span></div>`).join('')}
          <div><span>Shipping</span><span class="mono">Free</span></div>
          <div class="total"><span>Total</span><span>${money(total)}</span></div>
        </div>
        <form class="stack" id="checkoutForm" data-fade novalidate>
          <label class="field"><span>Full name*</span><input name="name" required autocomplete="name" value="${esc(user.name)}" /></label>
          <label class="field"><span>Address*</span><input name="address" required autocomplete="street-address" value="${esc(user.address || '')}" /></label>
          <label class="field"><span>City*</span><input name="city" required autocomplete="address-level2" value="${esc(user.city || '')}" /></label>
          <p class="mono muted">Demo store: no payment is taken.</p>
          <p class="err" id="checkoutErr"></p>
          <button class="btn-solid" type="submit">Place order · ${money(total)}</button>
        </form>
      </section>`;
    },

    async login(params) {
      const next = params.get('next') || 'orders';
      const mode = params.get('mode') === 'register' ? 'register' : 'login';
      if (user) {
        return `<section class="narrow"><span class="mono">Account</span><h1 class="h1" data-lines>Hi, ${esc(user.name.split(' ')[0])}</h1>
          <p class="lede">Signed in as ${esc(user.email)}.</p>
          <div class="buy-row">${btnArrow('#/orders', 'My orders')}<button class="btn-arrow" id="logout"><span>Log out</span><i aria-hidden="true">→</i></button></div></section>`;
      }
      return `
      <section class="narrow">
        <span class="mono">Account</span>
        <h1 class="h1" data-lines>${mode === 'login' ? 'Log in' : 'Join'}</h1>
        <div class="tabs" role="tablist">
          <button role="tab" aria-selected="${mode === 'login'}" data-mode="login" class="mono">Log in</button>
          <button role="tab" aria-selected="${mode === 'register'}" data-mode="register" class="mono">Create account</button>
        </div>
        <form class="stack" id="authForm" data-mode="${mode}" data-next="${esc(next)}" novalidate>
          ${mode === 'register' ? '<label class="field"><span>Name*</span><input name="name" required autocomplete="name" /></label>' : ''}
          <label class="field"><span>Email*</span><input name="email" type="email" required autocomplete="email" /></label>
          <label class="field"><span>Password*</span><input name="password" type="password" required minlength="6" autocomplete="${mode === 'login' ? 'current-password' : 'new-password'}" /></label>
          ${mode === 'register' ? `<label class="field"><span>Address*</span><input name="address" required autocomplete="street-address" /></label>
          <label class="field"><span>City*</span><input name="city" required autocomplete="address-level2" /></label>` : ''}
          <p class="err" id="authErr"></p>
          <button class="btn-solid" type="submit">${mode === 'login' ? 'Log in' : 'Create account'}</button>
        </form>
      </section>`;
    },

    async orders() {
      if (!user) { location.hash = '#/login?next=orders'; return null; }
      const list = await api.orders(user.id);
      return `
      <section class="narrow">
        <span class="mono">${list.length} orders</span>
        <h1 class="h1" data-lines>My orders</h1>
        ${list.length ? list.map((o) => `
          <div class="order" data-fade>
            <div class="order-top mono"><span>${esc(o.id)}</span><span>${new Date(o.createdAt).toLocaleDateString()}</span><span>${esc(o.status)}</span></div>
            ${o.items.map((i) => `<div class="price-row"><span>${esc(i.name)} × ${i.qty}</span><span class="mono">${money(i.qty * i.price)}</span></div>`).join('')}
            <div class="price-row"><strong>Total</strong><strong>${money(o.total)}</strong></div>
          </div>`).join('') : `<p class="lede muted">No orders yet.</p>${btnArrow('#/shop', 'Shop watches')}`}
      </section>`;
    },

    async done(params) {
      return `<section class="narrow"><span class="mono">Order ${esc(params.get('id'))}</span>
        <h1 class="h1" data-lines>Thank you</h1>
        <p class="lede">Your watch is being checked one last time before it ships. You'll find the order under My orders.</p>
        ${btnArrow('#/orders', 'My orders')}</section>`;
    },

    async about() {
      return `
      <section class="page-top"><span class="mono">Our story</span><h1 class="h1" data-lines>Small batches,<br />long lives</h1></section>
      <div class="wrap"><div class="card-img" data-clip style="aspect-ratio:16/8"><img ${SRC('1760135480339-6563e23a9248', [1000, 1600, 2200], '100vw')} alt="" data-parallax /></div></div>
      <section class="statement"><p data-lines>We started STRATA because good mechanical watches got either too loud or too expensive.</p></section>
      <section class="split" style="padding-bottom:120px">
        <div></div>
        <div class="stack">
          <p class="lede" data-lines>Each batch is a few hundred pieces at most. We design the case, source the movement, and assemble and test every watch in one workshop.</p>
          <p class="lede" data-lines>When a batch sells out, it is gone. The next one is always a little different.</p>
          ${btnArrow('#/shop', 'Shop the collection')}
        </div>
      </section>`;
    },

    notFound() {
      return `<section class="narrow"><span class="mono">404</span><h1 class="h1" data-lines>Lost time</h1><p class="lede">That page doesn't exist.</p>${btnArrow('#/', 'Back home')}</section>`;
    },
  };

  /* ---------------- router ---------------- */
  function parse() {
    const raw = location.hash.slice(1) || '/';
    const [path, qs] = raw.split('?');
    const parts = path.split('/').filter(Boolean);
    return { parts, params: new URLSearchParams(qs || '') };
  }

  async function resolve() {
    const { parts, params } = parse();
    const [a, b] = parts;
    if (!a) return views.home();
    if (a === 'shop') return views.shop(b);
    if (a === 'product' && b) return views.product(b);
    if (views[a] && a !== 'notFound' && a !== 'shop' && a !== 'product') return views[a](params);
    return views.notFound();
  }

  let first = true;
  let navId = 0;
  const within = (p, ms) => Promise.race([p, new Promise((r) => setTimeout(r, ms))]);
  async function navigate() {
    const my = ++navId;
    closeMenu(); closeBag(); closeQV(false);
    const wipe = $('#wipe');
    // wipe in; the timeout stops it hanging when the tab is in the background (no animation frames)
    if (animate && !first) await within(gsap.fromTo(wipe, { yPercent: 100 }, { yPercent: 0, duration: 0.55, ease: 'power3.inOut' }).then(), 700);
    const html = await resolve();
    if (my !== navId) return;          // a newer click won
    if (html === null) { if (animate) gsap.set(wipe, { yPercent: 100 }); return; } // view redirected
    if (hasGsap) ScrollTrigger.getAll().forEach((t) => t.kill());
    app.innerHTML = html;
    watchImgs(app);
    document.title = 'STRATA · ' + (app.querySelector('h1')?.textContent.trim() || 'Watches');
    scrollTop();
    bindView();
    if (animate) {
      if (!first) gsap.fromTo(wipe, { yPercent: 0 }, { yPercent: -100, duration: 0.6, ease: 'power3.inOut', delay: 0.05,
        onComplete: () => gsap.set(wipe, { yPercent: 100 }) });
      await within(document.fonts.ready, 1500);
      if (my !== navId) return;
      initMotion();
    }
    if (!first) app.focus({ preventScroll: true });
    first = false;
  }

  /* ---------------- motion ---------------- */
  function splitLines(el) {
    if (el.dataset.split) return $$('.line', el);
    const html = el.innerHTML;
    // break into word spans, keeping <br>
    const tokens = html.split(/(<br\s*\/?>)/i).flatMap((chunk, i) =>
      i % 2 ? ['<br>'] : chunk.split(/(\s+)/).filter((t) => t.length && !/^\s+$/.test(t)));
    el.innerHTML = tokens.map((t) => (t === '<br>' ? '<br>' : `<span class="w" style="display:inline-block">${t}</span>`)).join(' ');
    const lines = [];
    let top = null;
    $$('.w', el).forEach((w) => {
      const prev = w.previousSibling && w.previousSibling.previousSibling;
      const forced = prev && prev.nodeName === 'BR';
      if (top === null || Math.abs(w.offsetTop - top) > 4 || forced) { lines.push([]); top = w.offsetTop; }
      lines[lines.length - 1].push(w.innerHTML);
    });
    el.innerHTML = lines.map((l) => `<span class="line-mask"><span class="line">${l.join(' ')}</span></span>`).join('');
    el.dataset.split = '1';
    return $$('.line', el);
  }

  function initMotion() {
    // hero: title lines rise, chip fades, image parallax
    const heroTitle = $('[data-hero-title]');
    if (heroTitle) {
      const lines = splitLines(heroTitle);
      gsap.set(heroTitle, { visibility: 'visible' });
      gsap.from(lines, { yPercent: 110, duration: 1.3, ease: 'power4.out', stagger: 0.1, delay: 0.15 });
      gsap.fromTo('[data-hero-chip]', { autoAlpha: 0, y: 24 }, { autoAlpha: 1, y: 0, duration: 1, ease: 'power3.out', delay: 0.6 });
      gsap.fromTo('[data-hero-img]', { scale: 1.12 }, { scale: 1, duration: 2.2, ease: 'power2.out' });
      gsap.to('[data-hero-img]', { yPercent: 18, ease: 'none', scrollTrigger: { trigger: '.hero', start: 'top top', end: 'bottom top', scrub: true } });
      gsap.to(heroTitle, { yPercent: -30, ease: 'none', scrollTrigger: { trigger: '.hero', start: 'top top', end: 'bottom top', scrub: true } });
    }

    // every other [data-lines]: masked line reveal on enter
    $$('[data-lines]').filter((el) => el !== heroTitle).forEach((el) => {
      const lines = splitLines(el);
      gsap.set(el, { visibility: 'visible' });
      gsap.from(lines, { yPercent: 110, duration: 1.1, ease: 'power4.out', stagger: 0.08,
        scrollTrigger: { trigger: el, start: 'top 88%', once: true } });
    });

    // image wrappers: clip reveal from bottom + slight zoom out
    $$('[data-clip]').forEach((wrap) => {
      const img = $('img', wrap);
      const tl = gsap.timeline({ scrollTrigger: { trigger: wrap, start: 'top 90%', once: true } });
      tl.fromTo(wrap, { clipPath: 'inset(100% 0% 0% 0%)' }, { clipPath: 'inset(0% 0% 0% 0%)', duration: 1.2, ease: 'power4.inOut' })
        .from(img, { scale: 1.25, duration: 1.6, ease: 'power3.out' }, 0);
    });

    // parallax inside cards
    $$('[data-parallax]').forEach((img) => {
      gsap.fromTo(img, { yPercent: -5 }, { yPercent: 5, ease: 'none',
        scrollTrigger: { trigger: img.parentElement, start: 'top bottom', end: 'bottom top', scrub: true } });
    });

    // fade-up, batched so neighbours stagger
    const fades = $$('[data-fade]');
    gsap.set(fades, { autoAlpha: 0, y: 40 });
    ScrollTrigger.batch(fades, { start: 'top 92%', once: true,
      onEnter: (els) => gsap.to(els, { autoAlpha: 1, y: 0, duration: 1, ease: 'power3.out', stagger: 0.12, overwrite: true }) });

    // marquee scrubbed by scroll
    const mq = $('[data-marquee]');
    if (mq) gsap.fromTo(mq, { xPercent: 0 }, { xPercent: -33.333, ease: 'none',
      scrollTrigger: { trigger: mq, start: 'top bottom', end: 'bottom top', scrub: 0.6 } });

    // split: sticky media, image swaps as each step reaches centre
    const media = $('[data-split-media]');
    if (media) {
      const imgs = $$('img', media);
      // the photo stays in view with CSS position: sticky (no GSAP pin, which left a blank block)
      $$('[data-step]').forEach((li) => {
        const i = +li.dataset.step;
        ScrollTrigger.create({ trigger: li, start: 'top 60%', end: 'bottom 60%',
          onToggle: (self) => { if (self.isActive) imgs.forEach((im, j) => gsap.to(im, { autoAlpha: j === i ? 1 : 0, duration: 0.8, ease: 'power2.out', overwrite: true })); } });
      });
    }

    // footer contents rise in as the page lifts away
    gsap.from('.ftr-inner > *', { y: 60, autoAlpha: 0, stagger: 0.08, duration: 1, ease: 'power3.out',
      scrollTrigger: { trigger: '.ftr', start: 'top 85%', once: true } });

    // product page image slow zoom
    const pdpImg = $('[data-pdp-img]');
    if (pdpImg) gsap.fromTo(pdpImg, { scale: 1.15 }, { scale: 1, duration: 1.8, ease: 'power3.out' });

    ScrollTrigger.refresh();
  }

  /* ---------------- per-view bindings ---------------- */
  function bindView() {
    const qtyOut = $('#qty');
    $$('[data-q]').forEach((b) => b.addEventListener('click', () => {
      qtyOut.textContent = Math.max(1, Math.min(9, +qtyOut.textContent + +b.dataset.q));
    }));
    $$('[data-add-qty]').forEach((b) => b.addEventListener('click', () => addToCart(b.dataset.addQty, +qtyOut.textContent, b)));

    // shop: live search + sort without leaving the page
    const grid = $('#shopGrid');
    if (grid) {
      const base = () => (grid.dataset.cat ? products.filter((p) => p.category === grid.dataset.cat) : products);
      const redraw = () => {
        const list = shopFilter(base());
        grid.innerHTML = gridHtml(list);
        $('#shopCount').textContent = countLabel(list.length);
        watchImgs(grid);
        if (animate) {
          gsap.fromTo($$('.card, .shop-empty', grid), { autoAlpha: 0, y: 24 },
            { autoAlpha: 1, y: 0, duration: 0.6, ease: 'power3.out', stagger: 0.04, overwrite: true });
          ScrollTrigger.refresh();
        }
      };
      let t;
      $('#shopSearch').addEventListener('input', (e) => { shopState.q = e.target.value; clearTimeout(t); t = setTimeout(redraw, 140); });
      $('#shopSort').addEventListener('change', (e) => { shopState.sort = e.target.value; redraw(); });
      grid.addEventListener('click', (e) => { if (e.target.closest('#shopReset')) { shopState.q = ''; $('#shopSearch').value = ''; redraw(); $('#shopSearch').focus(); } });
      if (focusSearch) { focusSearch = false; $('#shopSearch').focus({ preventScroll: true }); }
    }

    // product page: hover to zoom into the watch (mouse only)
    const media = $('.pdp-media'), pimg = $('[data-pdp-img]');
    if (media && pimg && hasGsap && matchMedia('(hover: hover) and (pointer: fine)').matches) {
      media.classList.add('zoomable');
      const clamp = (v) => Math.max(0, Math.min(100, v));
      media.addEventListener('pointerenter', () => gsap.to(pimg, { scale: 1.9, duration: 0.6, ease: 'power3.out', overwrite: 'auto' }));
      media.addEventListener('pointermove', (e) => {
        const r = media.getBoundingClientRect();
        const x = clamp((((e.clientX - r.left) / r.width) - 0.08) / 0.84 * 100), y = clamp((((e.clientY - r.top) / r.height) - 0.1) / 0.8 * 100);
        gsap.set(pimg, { transformOrigin: `${x}% ${y}%` });
      });
      media.addEventListener('pointerleave', () => gsap.to(pimg, { scale: 1, duration: 0.6, ease: 'power3.out', overwrite: 'auto' }));
    }

    $$('.tabs [data-mode]').forEach((b) => b.addEventListener('click', () => {
      const { params } = parse(); params.set('mode', b.dataset.mode);
      location.hash = '#/login?' + params.toString();
    }));

    const auth = $('#authForm');
    if (auth) auth.addEventListener('submit', async (e) => {
      e.preventDefault();
      const f = Object.fromEntries(new FormData(auth));
      const err = $('#authErr');
      if (!/^\S+@\S+\.\S+$/.test(f.email || '')) return (err.textContent = 'Enter a valid email.');
      if ((f.password || '').length < 6) return (err.textContent = 'Password needs at least 6 characters.');
      if (auth.dataset.mode === 'register' && !f.name?.trim()) return (err.textContent = 'Enter your name.');
      if (auth.dataset.mode === 'register' && (!f.address?.trim() || !f.city?.trim())) return (err.textContent = 'Enter your address and city.');
      try {
        const u = auth.dataset.mode === 'register' ? await api.register(f) : await api.login(f);
        setUser(u); updateAccount();
        toast(`Welcome, ${u.name.split(' ')[0]}`);
        location.hash = '#/' + auth.dataset.next;
      } catch (ex) { err.textContent = ex.message; }
    });

    const logout = $('#logout');
    if (logout) logout.addEventListener('click', () => { setUser(null); updateAccount(); toast('Logged out'); navigate(); });

    const co = $('#checkoutForm');
    if (co) co.addEventListener('submit', async (e) => {
      e.preventDefault();
      const f = Object.fromEntries(new FormData(co));
      const err = $('#checkoutErr');
      if (!f.name.trim() || !f.address.trim() || !f.city.trim()) return (err.textContent = 'Fill in every field marked *.');
      const btn = $('button[type=submit]', co); btn.disabled = true; btn.textContent = 'Placing order…';
      try {
        const order = await api.createOrder({ userId: user.id, items: cart.map((c) => ({ productId: c.id, qty: c.qty })),
          shipping: { name: f.name, address: f.address, city: f.city } });
        cart = []; saveCart();
        products = await api.products();
        location.hash = '#/done?id=' + encodeURIComponent(order.id);
      } catch (ex) { err.textContent = ex.message; btn.disabled = false; btn.textContent = 'Try again'; }
    });
  }

  /* ---------------- bag ---------------- */
  function cartLines() {
    return cart.map((c) => ({ ...c, p: products.find((p) => p.id === c.id) })).filter((l) => l.p);
  }
  function addToCart(id, qty = 1, btn = null) {
    const p = products.find((x) => x.id === id);
    if (!p) return;
    const line = cart.find((c) => c.id === id);
    const want = (line ? line.qty : 0) + qty;
    if (want > p.stock) return toast(`Only ${p.stock} left in stock`);
    line ? (line.qty = want) : cart.push({ id, qty });
    saveCart(); bumpCount();
    if (btn) flashAdded(btn);
    // quick add from a card: stay on the page, offer the bag in a toast
    if (btn && btn.matches('[data-add]')) toast(`${p.name} added to your bag`, 'View bag', openBag);
    else { closeQV(false); openBag(); }
  }
  function bumpCount() { const c = $('#cartCount'); c.classList.remove('bump'); void c.offsetWidth; c.classList.add('bump'); }
  function flashAdded(btn) {
    if (!btn.dataset.label) btn.dataset.label = btn.textContent;
    btn.classList.add('is-added'); btn.textContent = 'Added ✓';
    clearTimeout(btn._t); btn._t = setTimeout(() => { btn.classList.remove('is-added'); btn.textContent = btn.dataset.label; }, 1500);
  }
  function renderBag() {
    const lines = cartLines();
    const count = lines.reduce((s, l) => s + l.qty, 0);
    $('#cartCount').textContent = count;
    $('#bagTitle').textContent = count ? `Your bag (${count})` : 'Your bag';
    $('#bagTotal').textContent = money(lines.reduce((s, l) => s + l.qty * l.p.price, 0));
    $('#bagCheckout').toggleAttribute('hidden', !lines.length);
    $('#bagItems').innerHTML = lines.length ? lines.map((l) => `
      <div class="bag-item">
        <img src="${IMG(l.p.img, 200)}" alt="" />
        <div><div class="name">${esc(l.p.name)}</div><div class="mono muted">${esc(l.p.size)} · ${money(l.p.price)}${l.qty > 1 ? ` · ${money(l.qty * l.p.price)}` : ''}</div>
          <div class="ctrl mono"><button data-dec="${l.id}" aria-label="One less">−</button><span>${l.qty}</span><button data-inc="${l.id}" aria-label="One more">+</button></div></div>
        <button class="mono muted" data-rm="${l.id}">Remove</button>
      </div>`).join('') : `<div class="bag-empty"><p>Your bag is empty.</p>${btnArrow('#/shop', 'Shop watches')}</div>`;
  }
  $('#bagItems').addEventListener('click', (e) => {
    if (e.target.closest('a')) return closeBag();
    const t = e.target.closest('button'); if (!t) return;
    const id = t.dataset.inc || t.dataset.dec || t.dataset.rm;
    const line = cart.find((c) => c.id === id); if (!line) return;
    if (t.dataset.inc) { const p = products.find((x) => x.id === id); if (line.qty >= p.stock) return toast(`Only ${p.stock} left`); line.qty++; }
    if (t.dataset.dec) line.qty--;
    if (t.dataset.rm || line.qty <= 0) cart = cart.filter((c) => c.id !== id);
    saveCart();
  });
  const openBag = () => { document.body.classList.add('bag-open'); $('#bag').setAttribute('aria-hidden', 'false'); lenis?.stop(); };
  const closeBag = () => { document.body.classList.remove('bag-open'); $('#bag').setAttribute('aria-hidden', 'true'); if (!document.body.classList.contains('menu-open') && !document.body.classList.contains('qv-open')) lenis?.start(); };

  /* ---------------- quick view ---------------- */
  const qv = $('#qv');
  let qvReturn = null;
  function openQV(id) {
    const p = products.find((x) => x.id === id); if (!p) return;
    qvReturn = document.activeElement;
    $('#qvBody').innerHTML = `
      <div class="qv-media"><img ${SRC(p.img, [500, 800, 1200], '(max-width: 760px) 100vw, 480px')} alt="${esc(p.name)} watch" /></div>
      <div class="qv-info">
        <span class="mono muted">${esc(catLabel(p.category))} / ${p.year || ''}</span>
        <h2 class="h2" id="qvTitle">${esc(p.name)}</h2>
        <p class="qv-price">${money(p.price)}</p>
        <p class="muted">${esc(p.tagline)}</p>
        <dl class="qv-specs">
          <div><dt class="mono muted">Case</dt><dd>${esc(p.size)}</dd></div>
          <div><dt class="mono muted">Water</dt><dd>${esc(p.water || '')}</dd></div>
          <div><dt class="mono muted">Movement</dt><dd>${esc(p.movement || '')}</dd></div>
          <div><dt class="mono muted">Stock</dt><dd>${p.stock > 0 ? (p.stock <= 10 ? `Only ${p.stock} left` : 'In stock') : 'Sold out'}</dd></div>
        </dl>
        <div class="buy-row">
          <div class="qty"><button data-qvq="-1" aria-label="Less">−</button><output id="qvQty">1</output><button data-qvq="1" aria-label="More">+</button></div>
          <button class="btn-solid" data-qv-add="${p.id}" ${p.stock === 0 ? 'disabled' : ''}>${p.stock === 0 ? 'Sold out' : 'Add to bag'}</button>
        </div>
        <a href="#/product/${p.id}" class="qv-more mono">View full details →</a>
      </div>`;
    watchImgs($('#qvBody'));
    document.body.classList.add('qv-open'); qv.setAttribute('aria-hidden', 'false'); lenis?.stop();
    $('#qvClose').focus({ preventScroll: true });
  }
  function closeQV(restoreFocus = true) {
    if (!document.body.classList.contains('qv-open')) return;
    document.body.classList.remove('qv-open'); qv.setAttribute('aria-hidden', 'true');
    if (!document.body.classList.contains('bag-open') && !document.body.classList.contains('menu-open')) lenis?.start();
    if (restoreFocus) qvReturn?.focus?.({ preventScroll: true });
  }
  qv.addEventListener('click', (e) => {
    if (e.target === qv || e.target.closest('#qvClose')) return closeQV();
    const q = e.target.closest('[data-qvq]');
    if (q) { const o = $('#qvQty'); o.textContent = Math.max(1, Math.min(9, +o.textContent + +q.dataset.qvq)); return; }
    const a = e.target.closest('[data-qv-add]');
    if (a) addToCart(a.dataset.qvAdd, +$('#qvQty').textContent, a);
  });
  $('#cartBtn').addEventListener('click', openBag);
  $('#bagClose').addEventListener('click', closeBag);
  $('#scrim').addEventListener('click', closeBag);

  /* ---------------- menu ---------------- */
  const openMenu = () => { document.body.classList.add('menu-open'); $('#menuBtn').setAttribute('aria-expanded', 'true'); $('#menu').setAttribute('aria-hidden', 'false'); lenis?.stop(); };
  function closeMenu() { document.body.classList.remove('menu-open'); $('#menuBtn').setAttribute('aria-expanded', 'false'); $('#menu').setAttribute('aria-hidden', 'true'); lenis?.start(); }
  $('#menuBtn').addEventListener('click', () => (document.body.classList.contains('menu-open') ? closeMenu() : openMenu()));
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { closeQV(); closeMenu(); closeBag(); }
    // "/" jumps to the shop search
    const typing = /^(INPUT|TEXTAREA|SELECT)$/.test(document.activeElement?.tagName || '');
    if (e.key === '/' && !typing && $('#shopSearch')) { e.preventDefault(); $('#shopSearch').focus({ preventScroll: true }); }
  });

  // header search icon: open the shop with the search box focused
  let focusSearch = false;
  $('#searchLink').addEventListener('click', (e) => {
    if ($('#shopSearch')) { e.preventDefault(); $('#shopSearch').focus({ preventScroll: true }); return; }
    focusSearch = true;
  });

  // header slides away while scrolling down, comes back on the way up; thin progress bar on top
  const hdr = $('#hdr'), prog = $('#progress');
  let lastY = 0, ticking = false;
  window.addEventListener('scroll', () => {
    if (ticking) return; ticking = true;
    requestAnimationFrame(() => {
      ticking = false;
      const y = window.scrollY, max = document.documentElement.scrollHeight - innerHeight;
      prog.style.transform = `scaleX(${max > 0 ? Math.min(1, y / max) : 0})`;
      hdr.classList.toggle('hdr-solid', y > 60);
      if (y > lastY && y > 160) hdr.classList.add('hdr-hidden'); else if (y < lastY || y <= 160) hdr.classList.remove('hdr-hidden');
      lastY = y;
    });
  }, { passive: true });

  /* ---------------- misc ---------------- */
  // "Add to bag" on cards (delegated, works for every view)
  app.addEventListener('click', (e) => {
    const q = e.target.closest('[data-qv]'); if (q) { e.preventDefault(); return openQV(q.dataset.qv); }
    const b = e.target.closest('[data-add]'); if (b) { e.preventDefault(); addToCart(b.dataset.add, 1, b); }
  });

  let toastT;
  function toast(msg, actionLabel, action) {
    const t = $('#toast'); t.textContent = msg;
    if (actionLabel) {
      const b = document.createElement('button'); b.className = 'toast-act'; b.textContent = actionLabel;
      b.addEventListener('click', () => { t.classList.remove('show'); action(); });
      t.append(b);
    }
    t.classList.add('show'); clearTimeout(toastT); toastT = setTimeout(() => t.classList.remove('show'), actionLabel ? 4000 : 2600);
  }

  function updateAccount() { $('#accountLink').setAttribute('aria-label', user ? `Account (${user.name})` : 'Log in'); }

  $('#newsForm').addEventListener('submit', (e) => {
    e.preventDefault();
    const f = e.target;
    if (!/^\S+@\S+\.\S+$/.test(f.email.value)) return toast('Enter a valid email');
    if (!f.ok.checked) return toast('Tick the box to agree');
    f.reset(); toast("You're on the list");
  });

  async function boot() {
    products = await api.products();
    const s = $('#apiStatus');
    s.textContent = api.mode === 'live' ? 'API live' : 'Demo data (API offline)';
    s.className = 'api-status ' + api.mode;
    if (api.mode === 'live' && api.productVersion) {
      const v = $('#productVersion');
      v.textContent = 'Product version: ' + api.productVersion; // textContent: always plain text, never HTML
      v.hidden = false;
    }
    renderBag(); updateAccount();
    window.addEventListener('hashchange', navigate);
    await navigate();
  }
  boot();
})();
