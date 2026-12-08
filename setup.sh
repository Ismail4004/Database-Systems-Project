#!/usr/bin/env bash
# Rebuilds the tournament_db database from sql/ and runs the tests.
# Usage:  ./setup.sh            (asks for your postgres password)
# Settings you can override: PGUSER (default postgres), PGHOST (default localhost), PGPORT (default 5432)
set -e
cd "$(dirname "$0")"

PSQL=$(command -v psql || true)
if [ -z "$PSQL" ]; then
  for d in "/c/Program Files/PostgreSQL"/*/bin /Library/PostgreSQL/*/bin /Applications/Postgres.app/Contents/Versions/latest/bin; do
    [ -x "$d/psql" ] || [ -x "$d/psql.exe" ] && PSQL="$d/psql"
  done
fi
if [ -z "$PSQL" ]; then
  echo "psql not found. Install PostgreSQL, or add its bin folder to PATH." >&2
  exit 1
fi

"$PSQL" -U "${PGUSER:-postgres}" -h "${PGHOST:-localhost}" -p "${PGPORT:-5432}" -d postgres -f sql/build.sql
