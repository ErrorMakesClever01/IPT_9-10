-- strata_db, product service schema: products table and the starting catalogue (the 8 STRATA watches).
-- Runs once, automatically, the first time strata_db is created (see 03-products.sh).
-- Column names match what the website expects (services/gateway/public/api.js).

CREATE TABLE products (
  id          text PRIMARY KEY,                    -- short name used in the URL, e.g. abyss-300
  name        text          NOT NULL,
  category    text          NOT NULL CHECK (category IN ('dive', 'chrono', 'dress', 'field', 'limited')),
  price       numeric(10,2) NOT NULL CHECK (price >= 0),
  size        text,                                -- case size, e.g. 41 mm
  stock       integer       NOT NULL DEFAULT 0 CHECK (stock >= 0),
  year        integer,
  movement    text,
  water       text,                                -- water resistance, e.g. 300 m
  tagline     text,                                -- one-line description
  notes       text[]        NOT NULL DEFAULT '{}', -- bullet points on the product page
  img         text,                                -- Unsplash photo id, the site builds the URL
  created_at  timestamptz   NOT NULL DEFAULT now(),
  updated_at  timestamptz   NOT NULL DEFAULT now()
);

CREATE INDEX products_category_idx ON products (category);

-- Keep updated_at current whenever a row changes.
CREATE FUNCTION set_updated_at() RETURNS trigger AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER products_updated_at
  BEFORE UPDATE ON products
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

INSERT INTO products (id, name, category, price, size, stock, year, movement, water, tagline, notes, img) VALUES
  ('abyss-300', 'Abyss 300', 'dive', 640.00, '41 mm', 24, 2026, 'Automatic, 42 h reserve', '300 m', 'A blue-dial diver with a steel bracelet, built for long days in the water.', ARRAY['Ceramic unidirectional bezel', 'Sapphire crystal, AR coated', 'Screw-down crown'], '1606387318469-bada9b642157'),
  ('meridian-chrono', 'Meridian Chrono', 'chrono', 820.00, '42 mm', 18, 2026, 'Mecha-quartz chronograph', '100 m', 'Three registers, one steel bracelet, zero fuss.', ARRAY['1/5 second chronograph', 'Tachymeter scale', 'Brushed and polished links'], '1677086522121-f6702cdbf07b'),
  ('nord-dress', 'Nord Dress', 'dress', 390.00, '38 mm', 40, 2025, 'Swiss quartz', '50 m', 'A slim white dial on a striped strap. Quiet on purpose.', ARRAY['6.8 mm thin case', 'Domed crystal', 'Woven nylon strap'], '1601776439841-4238740bf71b'),
  ('ember-gmt', 'Ember GMT', 'dive', 760.00, '40 mm', 9, 2026, 'Automatic GMT, 48 h reserve', '200 m', 'A second time zone on a steel bracelet, for the long way home.', ARRAY['24-hour GMT hand', 'Sunburst dial', 'Brushed steel bracelet'], '1621547001131-92acc73e39ad'),
  ('field-38', 'Field 38', 'field', 340.00, '38 mm', 55, 2025, 'Hand-wound, 60 h reserve', '100 m', 'A matte black tool watch on tan leather, happy on a mountain or a desk.', ARRAY['Matte black dial', 'Lume on hands and indices', 'Tan leather strap'], '1594619231897-7609cd81cdbe'),
  ('sahara-40', 'Sahara 40', 'dress', 450.00, '40 mm', 14, 2025, 'Automatic, 40 h reserve', '50 m', 'A deep blue dial on tan leather, made for weekends.', ARRAY['Sunray blue dial', 'Exhibition case back', 'Quick-release strap'], '1518131672697-613becd4fab5'),
  ('pilot-flieger', 'Pilot Steel', 'field', 520.00, '42 mm', 30, 2026, 'Automatic, 42 h reserve', '100 m', 'A black dial and steel bracelet with nothing to slow you down.', ARRAY['Anti-magnetic inner cage', 'Polished bezel', 'Steel bracelet'], '1597915489337-38741b220e53'),
  ('aurum-limited', 'Aurum Limited', 'limited', 1490.00, '41 mm', 5, 2026, 'Automatic, 70 h reserve', '200 m', 'Gold case, midnight blue dial. 150 pieces, each numbered on the case back.', ARRAY['Numbered edition of 150', 'Gold PVD case', 'Presentation box'], '1623998021661-dc7555b2213d');
