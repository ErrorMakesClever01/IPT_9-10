#!/bin/sh
# Runs once, the first time a database container starts with an empty volume.
# Creates the service's own login (APP_DB_USER) with no admin rights:
# it can connect only to its own database and use its own tables.
# The "postgres" superuser stays for admin work only; services never use it.
set -eu

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
  -v app_user="$APP_DB_USER" -v app_password="$APP_DB_PASSWORD" -v db="$POSTGRES_DB" <<'SQL'
CREATE ROLE :"app_user" LOGIN PASSWORD :'app_password'
  NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION;

-- Nobody connects to a database unless they are given access.
REVOKE ALL ON DATABASE :"db" FROM PUBLIC;
REVOKE ALL ON DATABASE postgres FROM PUBLIC;
GRANT CONNECT, TEMPORARY ON DATABASE :"db" TO :"app_user";

-- The service owns the public schema, so it can create and change its own tables.
ALTER SCHEMA public OWNER TO :"app_user";
SQL
