#!/bin/sh
# Runs once, the first time the shared database container starts with an empty volume.
# All services share ONE database (strata_db). For each service this creates:
#   - its own login (e.g. product_svc) with no admin rights
#   - its own schema with the same name, owned by that login
# A login can use only its own schema, so no service can read another service's tables.
# The "postgres" superuser stays for admin work only; services never use it.
set -eu

# Nobody connects or creates objects unless they are given access.
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -v db="$POSTGRES_DB" <<'SQL'
REVOKE ALL ON DATABASE :"db" FROM PUBLIC;
REVOKE ALL ON DATABASE postgres FROM PUBLIC;
REVOKE ALL ON SCHEMA public FROM PUBLIC;
SQL

create_app_user() {
  psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
    -v app_user="$1" -v app_password="$2" -v db="$POSTGRES_DB" <<'SQL'
CREATE ROLE :"app_user" LOGIN PASSWORD :'app_password'
  NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION;
GRANT CONNECT, TEMPORARY ON DATABASE :"db" TO :"app_user";

-- The service's own schema: it can create and change its own tables there, and nothing else.
CREATE SCHEMA :"app_user" AUTHORIZATION :"app_user";
-- Unqualified table names (SELECT * FROM products) resolve to the service's own schema.
ALTER ROLE :"app_user" IN DATABASE :"db" SET search_path = :"app_user";
SQL
}

create_app_user "$USER_DB_USER"    "$USER_DB_PASSWORD"
create_app_user "$PRODUCT_DB_USER" "$PRODUCT_DB_PASSWORD"
create_app_user "$ORDER_DB_USER"   "$ORDER_DB_PASSWORD"
