#!/bin/sh
# Runs once, the first time order_db is created (after db/init/01-app-user.sh).
# Creates the orders and order_items tables AS the order service's own login, so the service owns them.
set -eu

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
  -c "SET ROLE \"$APP_DB_USER\"" \
  -f /seed/orders.sql
