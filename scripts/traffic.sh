#!/usr/bin/env bash
# Sends test traffic through the gateway, so the Grafana dashboard has something to show.
#
# Usage: ./scripts/traffic.sh [mode] [seconds] [address]
#   ./scripts/traffic.sh                    normal traffic for 120 s on http://localhost:8080
#   ./scripts/traffic.sh refused 60         requests without a token for 60 s (401 panel)
#   ./scripts/traffic.sh mixed 90           both at the same time
#   ./scripts/traffic.sh normal 60 http://localhost:8090      the staging stack
#
# Modes:
#   normal   log in as admin, then read the cars and the brands    (expects 200)
#   refused  read the cars without a token                          (expects 401)
#   mixed    both
#
# Exit code: 0 when every answer was the expected one, 1 otherwise, 2 wrong usage.
# Press Ctrl+C to stop early: the summary is still printed.
set -euo pipefail
cd "$(dirname "$0")/.."

mode="${1:-normal}"
seconds="${2:-120}"
base="${3:-http://localhost:8080}"

if [[ ! "$mode" =~ ^(normal|refused|mixed)$ || ! "$seconds" =~ ^[0-9]+$ ]]; then
  echo "usage: $0 [normal|refused|mixed] [seconds] [address]" >&2
  exit 2
fi

log() { echo "[$(date +%H:%M:%S)] $*"; }

# The stack must answer first, or every request would fail.
if ! ./scripts/wait-healthy.sh "$base/health" 3 2 >/dev/null 2>&1; then
  echo "[TRAFFIC] $base does not answer. Start the stack first:" >&2
  echo "          docker compose --profile monitoring up -d --wait" >&2
  exit 1
fi

token=""
if [[ "$mode" != "refused" ]]; then
  token=$(curl -s -D - -o /dev/null -H 'Content-Type: application/json' \
    -d '{"username":"admin","password":"admin123"}' "$base/auth/login" \
    | tr -d '\r' | sed -n 's/^[Aa]uthorization: //p')
  if [[ -z "$token" ]]; then
    echo "[TRAFFIC] login as admin failed on $base/auth/login" >&2
    exit 1
  fi
fi

declare -A codes=()
total=0
unexpected=0

# One curl process sends a whole batch of requests: starting a program is slow on Windows
# (Git Bash), sending a request is not. curl prints one HTTP status per request; each one
# is counted, and counted as unexpected when it differs from the expected status.
batch() {
  local expected="$1"; shift
  local code
  while read -r code; do
    code="${code%$'\r'}"   # curl for Windows ends each line with \r
    codes[$code]=$(( ${codes[$code]:-0} + 1 ))
    total=$(( total + 1 ))
    if [[ "$code" != "$expected" ]]; then unexpected=$(( unexpected + 1 )); fi
  done < <(curl -s --max-time 20 -w '%{http_code}\n' "$@" || true)
}

# Five times each address, every answer thrown away (-o /dev/null before each address).
five_times() { local url; for url in "$@"; do for _ in 1 2 3 4 5; do printf '%s\n' -o /dev/null "$url"; done; done; }

summary() {
  local parts=""
  for code in "${!codes[@]}"; do parts+="$code x ${codes[$code]}  "; done
  log "sent $total requests in $(( SECONDS - start )) s: ${parts:-none}"
  if [[ $unexpected -eq 0 ]]; then
    log "every answer was the expected one"
    exit 0
  fi
  log "$unexpected unexpected answer(s): look at docker compose logs --tail=50" >&2
  exit 1
}
trap summary INT

mapfile -t with_token < <(five_times "$base/api/all" "$base/brand")
mapfile -t without_token < <(five_times "$base/api/all")

# $SECONDS is Bash's own clock: no program to start, unlike date.
start=$SECONDS
end=$(( start + seconds ))
log "mode $mode for $seconds s on $base. Watch Grafana: http://localhost:3000 (graphs follow within about 30 s)"

next_report=$(( start + 10 ))
while (( SECONDS < end )); do
  if [[ "$mode" != "refused" ]]; then
    batch 200 -H "Authorization: Bearer $token" "${with_token[@]}"
  fi
  if [[ "$mode" != "normal" ]]; then
    batch 401 "${without_token[@]}"
  fi
  if (( SECONDS >= next_report )); then
    log "$total requests so far"
    next_report=$(( next_report + 10 ))
  fi
done

summary
