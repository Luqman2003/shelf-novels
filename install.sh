#!/usr/bin/env bash
# shelf-novels — the light-novel add-on.
#
#   ./install.sh ../shelf-server     read settings from a checkout
#   ./install.sh                     look in the usual places
#
# Everything it needs already exists in shelf-server's .env: the
# password, the origin, and where the books live. Copying those by hand
# is how they drift, and a drifted password is a Discover tab that 401s
# against a catalog that just let you in.
#
# Idempotent: re-running keeps your existing .env.

set -euo pipefail
cd "$(dirname "$0")"

say()  { printf '\033[1m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*" >&2; }
die()  { printf '\033[31m%s\033[0m\n' "$*" >&2; exit 1; }

# --- requirements ------------------------------------------------------

command -v docker >/dev/null 2>&1 || die \
  "Docker isn't installed yet. Follow https://luqman2003.github.io/shelf-server/setup first."

if docker compose version >/dev/null 2>&1; then
  COMPOSE=(docker compose)
elif command -v docker-compose >/dev/null 2>&1; then
  COMPOSE=(docker-compose)
else
  die "Docker Compose is not available. Install the compose plugin."
fi

docker info >/dev/null 2>&1 || die \
  "Can't reach Docker. Check that it is running, then run this again.
On Linux, also check that your user is in the docker group."

# --- find shelf-server -------------------------------------------------

find_server() {
  local candidate
  for candidate in "${1:-}" ../shelf-server ../Shelf-server ~/shelf-server; do
    [ -n "$candidate" ] || continue
    [ -f "$candidate/.env" ] && [ -d "$candidate/data" ] && {
      (cd "$candidate" && pwd); return 0
    }
  done
  return 1
}

read_var() {  # read_var FILE NAME — the value, unquoted, or empty
  awk -F= -v k="$2" '$1 == k { sub(/^[^=]*=/, ""); gsub(/^"|"$/, ""); print; exit }' "$1" 2>/dev/null
}

# --- .env --------------------------------------------------------------

if [ -f .env ]; then
  say "Using the existing .env (delete it to start over)."
else
  server=$(find_server "${1:-}") || die \
    "Could not find a shelf-server checkout with a .env and a data folder.
Install shelf-server first, then run:  ./install.sh /path/to/shelf-server"

  say "Reading settings from ${server}"

  password=$(read_var "$server/.env" ADMIN_PASSWORD)
  username=$(read_var "$server/.env" ADMIN_USERNAME)
  base=$(read_var "$server/.env" BASE_URL)
  network=$(read_var "$server/.env" SHELF_NETWORK)

  [ -n "$password" ] || die "shelf-server's .env has no ADMIN_PASSWORD. Run its install.sh first."

  sed -e "s|^SHELF_DATA=.*|SHELF_DATA=${server}/data|" \
      -e "s|^ADMIN_USERNAME=.*|ADMIN_USERNAME=${username:-shelf}|" \
      -e "s|^ADMIN_PASSWORD=.*|ADMIN_PASSWORD=${password}|" \
      -e "s|^BASE_URL=.*|BASE_URL=${base}|" \
      -e "s|^SHELF_NETWORK=.*|SHELF_NETWORK=${network:-shelf}|" \
      .env.example > .env
  chmod 600 .env
  say "Wrote .env, matching shelf-server."
fi

# shellcheck disable=SC1091
. ./.env

[ -n "${SHELF_DATA:-}" ] || die "SHELF_DATA is empty in .env. Point it at shelf-server's data folder."
[ -d "$SHELF_DATA" ] || die "No such folder: $SHELF_DATA"

# The server's address can change later, and covers and links built on the
# old one stop loading. SHELF_DATA says which server this belongs to.
server_env="$(dirname "$SHELF_DATA")/.env"
base=$(read_var "$server_env" BASE_URL || true)
if [ -n "$base" ] && [ "$base" != "${BASE_URL:-}" ]; then
  sed "s|^BASE_URL=.*|BASE_URL=${base}|" .env > .env.new && cat .env.new > .env && rm .env.new
  export BASE_URL="$base"
  say "Changed the address to ${base}, matching shelf-server."
fi

# The shim writes these; seed them so the first run has somewhere to
# look rather than creating them at an awkward moment.
mkdir -p "$SHELF_DATA/books"

# Before the split, these sat beside the compose file rather than in
# data/. The shim now reads them from data/ only, and a missing
# sources.txt does not fail loudly — it falls back to searching all 221
# plugins, so a three-minute search is the only symptom. A missing
# library.txt is quieter still: the nightly sync simply updates
# nothing. So carry them across rather than leaving someone to find
# that out.
STRANDED="$(dirname "$SHELF_DATA")"
for f in sources.txt library.txt; do
  if [ ! -f "$SHELF_DATA/$f" ] && [ -f "$STRANDED/$f" ]; then
    cp "$STRANDED/$f" "$SHELF_DATA/$f"
    say "Moved $f into $SHELF_DATA (it predates the repository split)."
  fi
done

[ -f "$SHELF_DATA/library.txt" ] || cat > "$SHELF_DATA/library.txt" <<'TXT'
# One novel per line, as `plugin:path` — but you should not need to
# edit this by hand. Use the Discover tab in the app; it writes here.
TXT
[ -f "$SHELF_DATA/sources.txt" ] || cp sources.txt "$SHELF_DATA/sources.txt" 2>/dev/null || true

docker network inspect "${SHELF_NETWORK:-shelf}" >/dev/null 2>&1 || die \
  "No Docker network called '${SHELF_NETWORK:-shelf}'.
That network belongs to shelf-server — start it first, then run this."

# --- up ----------------------------------------------------------------

say "Building and starting…"
"${COMPOSE[@]}" up -d --build

say "Almost there…"
for _ in $(seq 1 45); do
  if curl -fsS -o /dev/null -u "${ADMIN_USERNAME:-shelf}:${ADMIN_PASSWORD}" \
      "http://127.0.0.1:${DISCOVER_PORT:-3001}/healthz" 2>/dev/null; then
    ok=1; break
  fi
  sleep 2
done

printf '\n'
if [ "${ok:-}" != 1 ]; then
  warn "shelf-novels did not start in 90 seconds."
  warn "Look at: ${COMPOSE[*]} logs"
  exit 1
fi

say "shelf-novels is running."
printf '\n'
printf '  Open this page and sign in with your Shelf Server login:\n\n'
printf '      %s/discover/\n' "${BASE_URL:-http://127.0.0.1:${DISCOVER_PORT:-3001}}"
printf '\n'
printf '  Search for a novel and press + to add it. It shows up in Shelf.\n'
printf '  New chapters are fetched every %s hours.\n' "${SYNC_INTERVAL_HOURS:-24}"
printf '\n'
