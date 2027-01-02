#!/bin/sh
# Runs once, the first time user_db is created (after db/init/01-app-user.sh).
# Creates the users table AS the user service's own login, so the service owns it.
set -eu

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
  -c "SET ROLE \"$APP_DB_USER\"" \
  -f /seed/users.sql
