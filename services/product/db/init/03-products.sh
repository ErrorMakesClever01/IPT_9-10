#!/bin/sh
# Runs once, the first time the shared strata_db is created (after db/init/01-app-users.sh).
# Creates the products table and loads the starting catalogue AS the product
# service's own login, inside the service's own schema, so the service owns its table.
set -eu

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
  -c "SET ROLE \"$PRODUCT_DB_USER\"" \
  -c "SET search_path TO \"$PRODUCT_DB_USER\"" \
  -f /seed/products.sql
