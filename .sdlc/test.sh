#!/usr/bin/env bash
# Tests and a trial server on a throwaway PostgreSQL. Never touches the dev, staging or production containers.
#   .sdlc/test.sh unit                 lint, migration files, and all tests from before the workflow
#   .sdlc/test.sh acceptance [args]    the tests of the criteria; args go to pytest
#   .sdlc/test.sh migrations           the new migrations of this branch: forward, back, forward
#   .sdlc/test.sh serve [port]         the product with an empty database, until `stop` or two hours (default port 8765)
#   .sdlc/test.sh stop [port]          stops that product and removes its database
set -euo pipefail
cd "$(dirname "$0")/.."

# Nothing from the caller's shell may reach a real service.
unset DEEPSEEK_API_KEY EMAIL_HOST EMAIL_HOST_USER EMAIL_HOST_PASSWORD GOOGLE_CLIENT_ID GOOGLE_CLIENT_SECRET VIRTUAL_ENV
export DJANGO_DEBUG=true DJANGO_SECRET_KEY=only-for-tests UV_FROZEN=1
renice -n 19 $$ >/dev/null 2>&1 || true

what="${1:-}"; shift || true
base="$(git merge-base HEAD origin/develop 2>/dev/null || git merge-base HEAD develop 2>/dev/null || true)"

pidfile="${TMPDIR:-/tmp}/share-expense-serve-${1:-8765}.pid"      # only `serve` and `stop` use it

database() {
  db="sdlc-share-expense-$$-$RANDOM"
  trap 'docker rm -f "$db" >/dev/null 2>&1 || true' EXIT
  trap 'exit 130' INT TERM HUP
  # The time limit removes the container also when this script was killed.
  docker run -d --rm --name "$db" --memory 512m --tmpfs /var/lib/postgresql -p 127.0.0.1::5432 \
    -e POSTGRES_PASSWORD=test -e POSTGRES_DB=share_expense postgres:18-alpine \
    timeout "${1:-3600}" docker-entrypoint.sh postgres -c fsync=off -c synchronous_commit=off -c full_page_writes=off -c jit=off -c autovacuum=off >/dev/null
  for _ in $(seq 60); do
    docker exec "$db" pg_isready -q -h 127.0.0.1 -U postgres 2>/dev/null && break
    sleep 0.5
  done
  DATABASE_URL="postgres://postgres:test@$(docker port "$db" 5432 | head -1)/share_expense"
  export DATABASE_URL
  # Before Django starts: it keeps the translations that it finds first, and a new worktree has no compiled ones.
  uv run python -c 'import pathlib, polib; [polib.pofile(str(p)).save_as_mofile(str(p.with_suffix(".mo"))) for p in pathlib.Path("locale").glob("*/LC_MESSAGES/django.po")]'
}

case "$what" in
  unit)
    uv run ruff check --quiet .
    uv run ruff format --check --quiet . || { echo "ruff format would change files"; exit 1; }
    database
    uv run python manage.py makemigrations --check --dry-run >/dev/null || { echo "a model changed without its migration"; exit 1; }
    PYTHONPATH=.sdlc uv run --with pytest-xdist==3.8.0 pytest --ds=fast_settings tests --ignore tests/acceptance \
      -q --tb=short --disable-warnings -n 2 --dist worksteal "$@"
    ;;
  acceptance)
    database
    PYTHONPATH=.sdlc uv run pytest --ds=fast_settings tests/acceptance -q --tb=short --disable-warnings "$@"
    ;;
  migrations)
    new="$( { [ -n "$base" ] && git diff --name-only --diff-filter=A "$base" -- 'apps/*/migrations/0*.py'; git ls-files --others --exclude-standard -- 'apps/*/migrations/0*.py'; } | sort -u)"
    [ -n "$new" ] || { echo "no new migration"; exit 0; }
    database
    uv run python manage.py migrate --noinput -v0
    for app in $(echo "$new" | cut -d/ -f2 | sort -u); do
      first="$(echo "$new" | grep "^apps/$app/" | sort | head -1)"
      before="$(find "apps/$app/migrations" -name '0*.py' -exec basename {} \; | sort | awk -v f="$(basename "$first")" '$0 == f {print last} {last = $0}')"
      uv run python manage.py migrate "$app" "$([ -n "$before" ] && basename "$before" .py || echo zero)" --noinput -v0
    done
    uv run python manage.py migrate --noinput -v0
    echo "forward, back and forward: ok"
    ;;
  serve)
    database 7200
    uv run python manage.py migrate --noinput -v0
    echo "http://127.0.0.1:${1:-8765} with an empty database. For manage.py in another shell:"
    echo "export DJANGO_DEBUG=true DJANGO_SECRET_KEY=only-for-tests DATABASE_URL=$DATABASE_URL"
    timeout 7200 uv run python manage.py runserver --noreload "127.0.0.1:${1:-8765}" &
    server=$!
    trap 'kill "$server" 2>/dev/null; docker rm -f "$db" >/dev/null 2>&1; rm -f "$pidfile"' EXIT
    echo $$ > "$pidfile"
    wait "$server"
    ;;
  stop)
    [ -f "$pidfile" ] || { echo "nothing runs on port ${1:-8765}"; exit 0; }
    pid="$(cat "$pidfile")"
    if [[ "$(ps -o args= -p "$pid" 2>/dev/null)" == *"test.sh serve"* ]]; then kill "$pid"; echo "stopped"
    else rm -f "$pidfile"; echo "it had already ended"; fi      # the number may belong to another program now
    ;;
  *) sed -n '2,7p' "$0"; exit 2 ;;
esac
