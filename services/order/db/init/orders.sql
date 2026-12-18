-- strata_db, order service schema: orders and their lines. Runs once, the first time strata_db is created (see 04-orders.sh).
-- user_id and product_id point to rows in OTHER services' schemas, so there is no
-- foreign key for them: the order service checks them by calling those services.
-- Each line keeps the product name and price at the time of the order.

CREATE TABLE orders (
  id            text PRIMARY KEY,                -- e.g. ST-7K2QXA, shown to the customer
  user_id       bigint        NOT NULL,          -- id from the user service
  status        text          NOT NULL DEFAULT 'CONFIRMED'
                CHECK (status IN ('CONFIRMED', 'SHIPPED', 'DELIVERED', 'CANCELLED')),
  total         numeric(10,2) NOT NULL CHECK (total >= 0),
  ship_name     text          NOT NULL,
  ship_address  text          NOT NULL,
  ship_city     text          NOT NULL,
  created_at    timestamptz   NOT NULL DEFAULT now(),
  updated_at    timestamptz   NOT NULL DEFAULT now()
);

CREATE INDEX orders_user_idx ON orders (user_id, created_at DESC);

CREATE TABLE order_items (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  order_id    text          NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
  product_id  text          NOT NULL,          -- id from the product service
  name        text          NOT NULL,
  price       numeric(10,2) NOT NULL CHECK (price >= 0),
  qty         integer       NOT NULL CHECK (qty > 0)
);

CREATE INDEX order_items_order_idx ON order_items (order_id);

-- Keep updated_at current whenever an order changes.
CREATE FUNCTION set_updated_at() RETURNS trigger AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER orders_updated_at
  BEFORE UPDATE ON orders
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();
