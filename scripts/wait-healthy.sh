#!/usr/bin/env bash
# Waits until a health URL answers with HTTP 2xx.
# Exit code: 0 when it becomes healthy, 1 when it is still unhealthy after every try.
# A deployment that "succeeded" proves nothing until this check passes (Workshop 5).
#
# Usage: ./scripts/wait-healthy.sh [url] [tries] [seconds between tries]
#   ./scripts/wait-healthy.sh                                  -> http://localhost:8080/health, 12 x 5 s
#   ./scripts/wait-healthy.sh http://localhost:8082/health 30 2
set -euo pipefail

url="${1:-http://localhost:8080/health}"
tries="${2:-12}"
delay="${3:-5}"

for i in $(seq 1 "$tries"); do
  if body=$(curl -fsS --max-time 5 "$url" 2>/dev/null); then
    # Keep the log readable: one line, at most 120 characters of the answer.
    echo "[HEALTHY] $url answered after $i try(s): $(printf '%s' "$body" | tr -d '\r\n' | cut -c1-120)"
    exit 0
  fi
  echo "[WAIT]    $url not healthy yet ($i/$tries)"
  sleep "$delay"
done

echo "[UNHEALTHY] $url did not answer 2xx after $tries tries" >&2
exit 1
