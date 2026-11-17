
#!/usr/bin/env bash
set -Eeuo pipefail

# URL Shortener ECS v2 — Local database security test runner.
# Requires Docker, Docker Compose and the local PostgreSQL service.

cd "$(dirname "${BASH_SOURCE[0]}")/.."

DB_CONTAINER="url-shortener-ecs-v2-postgres-1"
DB_NETWORK="url-shortener-ecs-v2_default"
TEST_DB="url_security_test_$(date +%s)_$$"

# Never use this script against a remote database.
if [[ "$(docker inspect "$DB_CONTAINER" \
    --format '{{.State.Running}}' 2>/dev/null)" != "true" ]]; then
    echo "ERROR: Local PostgreSQL container is not running."
    exit 1
fi

if [[ "$(docker inspect "$DB_CONTAINER" \
    --format '{{index .Config.Labels "com.docker.compose.project"}}' 2>/dev/null)" != "url-shortener-ecs-v2" ]]; then
    echo "ERROR: Unexpected PostgreSQL container."
    exit 1
fi

db_admin() {
    docker compose exec -T postgres \
        sh -c 'exec psql -X -U "$POSTGRES_USER" -d postgres -v ON_ERROR_STOP=1 "$@"' \
        sh "$@"
}

cleanup() {
    local result=$?
    trap - EXIT

    echo "Cleaning up temporary database: $TEST_DB"

    if [[ "${DB_CREATED:-false}" == "true" ]]; then
        if ! db_admin -c "DROP DATABASE IF EXISTS \"$TEST_DB\" WITH (FORCE);"; then
            echo "ERROR: Temporary database cleanup failed."
            result=1
        fi
    fi

    exit "$result"
}

trap cleanup EXIT

echo "Creating isolated database: $TEST_DB"
db_admin -c "CREATE DATABASE \"$TEST_DB\";"
DB_CREATED=true

for migration in database/migrations/[0-9][0-9][0-9]_*.sql; do
    echo "Applying: $migration"

    docker compose exec -T postgres \
        sh -c 'psql -X -U "$POSTGRES_USER" -d "$1" -v ON_ERROR_STOP=1 -1' \
        sh "$TEST_DB" < "$migration"
done

echo "Running automated PostgreSQL security tests..."

DB_PASSWORD="$(docker compose exec -T postgres \
    printenv POSTGRES_PASSWORD | tr -d '\r\n')"

docker run --rm \
    --network "$DB_NETWORK" \
    -v "$PWD:/app:ro" \
    -w /app \
    -e PGHOST=postgres \
    -e PGPORT=5432 \
    -e PGUSER=app \
    -e PGPASSWORD="$DB_PASSWORD" \
    -e PGDATABASE="$TEST_DB" \
    python:3.12-slim \
    sh -c '
        pip install --quiet --root-user-action=ignore pytest psycopg2-binary &&
        python -m pytest tests/security/test_database_permissions.py \
            -v -p no:cacheprovider
    '
# Run the Go worker idempotency test against the temporary PostgreSQL database
echo "Running Go worker idempotency test..."

docker run --rm \
    --network "$DB_NETWORK" \
    -v "$PWD/services/worker:/app:ro" \
    -w /app \
    -e PGPASSWORD="$DB_PASSWORD" \
    -e "DATABASE_URL=postgres://app@postgres:5432/${TEST_DB}?sslmode=disable" \
    golang:1.25 \
    go test -v -count=1 -run '^TestProcessClickEventIdempotency$' ./...

echo "Database security validation passed."
