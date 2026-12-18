#!/bin/sh
# Runs once, the first time the shared strata_db is created (after db/init/01-app-users.sh).
# Creates the orders and order_items tables AS the order service's own login, inside the service's own schema, so the service owns them.
set -eu

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
  -c "SET ROLE \"$ORDER_DB_USER\"" \
  -c "SET search_path TO \"$ORDER_DB_USER\"" \
  -f /seed/orders.sql
