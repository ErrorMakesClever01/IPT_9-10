#!/bin/sh
# Runs once, the first time product_db is created (after db/init/01-app-user.sh).
# Creates the products table and loads the starting catalogue AS the product
# service's own login, so the service owns its table.
set -eu

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
  -c "SET ROLE \"$APP_DB_USER\"" \
  -f /seed/products.sql
