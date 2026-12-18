-- strata_db, user service schema: the users table. Runs once, the first time strata_db is created (see 02-users.sh).
-- Passwords are never stored: only a bcrypt hash of them.

CREATE TABLE users (
  id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name           text        NOT NULL,
  email          text        NOT NULL,             -- stored in lower case
  password_hash  text        NOT NULL,             -- bcrypt hash, never the password itself
  address        text,
  city           text,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT users_email_unique UNIQUE (email),
  CONSTRAINT users_email_lower CHECK (email = lower(email))
);

-- Keep updated_at current whenever a row changes.
CREATE FUNCTION set_updated_at() RETURNS trigger AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER users_updated_at
  BEFORE UPDATE ON users
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();
