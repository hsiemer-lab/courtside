#!/usr/bin/env bash
# Phase 0 data spike: fetches leagues, schedule and live data from the candidate providers.
# Usage:
#   API_BASKETBALL_KEY=... THESPORTSDB_KEY=... ./tools/data-spike.sh
# Without keys only the free TheSportsDB v1 checks run (test key "123", max 15 events).
# If the key is stored as a network secret in the cloud environment, pass any placeholder
# value (e.g. API_BASKETBALL_KEY=proxy): the proxy replaces the header.
# Output goes to tools/spike-output/ (git-ignored).
set -euo pipefail

SEASON_TSDB="2026-2027"
SEASON_APIB="${SEASON_APIB:-2026-2027}"
OUT="$(cd "$(dirname "$0")" && pwd)/spike-output"
mkdir -p "$OUT"

fetch() { # fetch <outfile> <url> [header...]
  local out="$1" url="$2"; shift 2
  local args=(-sS --max-time 30 -o "$OUT/$out" -w "%{http_code}")
  for h in "$@"; do args+=(-H "$h"); done
  printf '%-45s HTTP %s\n' "$out" "$(curl "${args[@]}" "$url")"
}

echo "== TheSportsDB v1 (free test key)"
V1="https://www.thesportsdb.com/api/v1/json/123"
fetch tsdb-v1-leagues-germany.json "$V1/search_all_leagues.php?c=Germany&s=Basketball"
for id in 4441 5132 5787; do
  fetch "tsdb-v1-season-$id.json" "$V1/eventsseason.php?id=$id&s=$SEASON_TSDB"
done

if [[ -n "${THESPORTSDB_KEY:-}" ]]; then
  echo "== TheSportsDB v2 (premium)"
  V2="https://www.thesportsdb.com/api/v2/json"
  H="X-API-KEY: $THESPORTSDB_KEY"
  for id in 4441 5132 5787; do
    fetch "tsdb-v2-schedule-$id.json" "$V2/schedule/league/$id/$SEASON_TSDB" "$H"
  done
  fetch tsdb-v2-livescore-basketball.json "$V2/livescore/basketball" "$H"
else
  echo "(THESPORTSDB_KEY not set, skipping v2)"
fi

if [[ -n "${API_BASKETBALL_KEY:-}" ]]; then
  echo "== API-Basketball"
  AB="https://v1.basketball.api-sports.io"
  H="x-apisports-key: $API_BASKETBALL_KEY"
  fetch apib-status.json "$AB/status" "$H"
  fetch apib-leagues-germany.json "$AB/leagues?country=Germany" "$H"
  # 40 BBL, 41 DBBL Women, 42 Pro A, 43 Pro B (verified 2026-11-30).
  # The free plan only allows seasons 2022-2024 and dates from yesterday to tomorrow.
  for id in ${APIB_LEAGUE_IDS:-40 41 42 43}; do
    fetch "apib-games-$id.json" "$AB/games?league=$id&season=$SEASON_APIB" "$H"
    fetch "apib-standings-$id.json" "$AB/standings?league=$id&season=$SEASON_APIB" "$H"
  done
  fetch apib-games-today.json "$AB/games?date=$(date -u +%F)&timezone=Europe/Berlin" "$H"
else
  echo "(API_BASKETBALL_KEY not set, skipping API-Basketball)"
fi

echo "Done. Files in $OUT"
