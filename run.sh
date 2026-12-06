#!/usr/bin/env bash
set -euo pipefail

PSQL="docker compose exec -T db psql -U osbb -d osbb -v ON_ERROR_STOP=1"
PSQL_DEMO="docker compose exec -T db psql -U osbb -d osbb"

FILES=(
  reset.sql
  schema.sql
  data_generator.sql
  queries.sql
  indexes.sql
  inspect.sql
)

for f in "${FILES[@]}"; do
  if [ -f "sql/$f" ]; then
    echo ">>> sql/$f"
    $PSQL -f "/sql/$f"
  else
    echo "!!! skipped (not found): sql/$f"
  fi
done

DEMOS=(
  scenarios.sql
  transaction.sql
  concurrent_users.sql
)

for f in "${DEMOS[@]}"; do
  echo ">>> sql/$f (expected errors are part of the demo)"
  $PSQL_DEMO -f "/sql/$f" || true
done

echo "Done -_-"
