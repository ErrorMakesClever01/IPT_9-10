#!/bin/bash
set -euo pipefail                     # stop at the first error
cd ~
export PGHOST="<RDS_ENDPOINT>"
export PGDATABASE=strata_db PGUSER=postgres
export PGSSLMODE=verify-full PGSSLROOTCERT=$HOME/global-bundle.pem
read -rsp "strata-db admin password: " PGPASSWORD; echo; export PGPASSWORD

# read one setting from .env, without printing it
val() { grep "^$1=" strata/.env | cut -d= -f2- | sed -E "s/^[\"'](.*)[\"']$/\1/"; }

for s in USER PRODUCT ORDER; do
  export SVC_USER="$(val ${s}_DB_USER)" SVC_PASS="$(val ${s}_DB_PASSWORD)"
  export SQL_FILE="$(ls strata/services/${s,,}/db/init/*.sql)"
  echo "Setting up $SVC_USER"
  # -1 = all or nothing: if one line fails, this service is rolled back
  psql -q -v ON_ERROR_STOP=1 -1 -f - <<'SQL'
\getenv u SVC_USER
\getenv p SVC_PASS
\getenv f SQL_FILE
CREATE ROLE :"u" LOGIN PASSWORD :'p';      -- the service's own login
GRANT :"u" TO CURRENT_USER;                -- RDS admin needs this to act as it
CREATE SCHEMA :"u" AUTHORIZATION :"u";     -- its own area in the database
ALTER ROLE :"u" SET search_path = :"u";
SET ROLE :"u";
SET search_path = :"u";
\i :f
SQL
done

echo "Tables:"
psql -c "select schemaname, tablename from pg_tables where schemaname not in ('pg_catalog','information_schema') order by 1,2"
echo "Watches, read with the product login (should be 8):"
PGUSER="$(val PRODUCT_DB_USER)" PGPASSWORD="$(val PRODUCT_DB_PASSWORD)" psql -Atc "select count(*) from products"
