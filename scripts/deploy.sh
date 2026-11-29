#!/usr/bin/env bash
# Deploys one released version to staging. Only the health checks decide if it worked:
# a container that started is not yet a service that answers (Workshop 5).
#
# Usage: ./scripts/deploy.sh vX.Y.Z
#   AUTO_ROLLBACK=1 ./scripts/deploy.sh vX.Y.Z    on failure, go back to the last healthy version
#   COMPOSE_PROFILES=monitoring ./scripts/deploy.sh vX.Y.Z    also run Prometheus and Grafana
#
# Exit code: 0 healthy, 1 unhealthy (rolled back or not), 2 wrong usage.
# State (ignored by Git): .env.deploy holds the version in service, .deploy/history one line
# per deployment: "<time> <version> healthy|failed".
set -euo pipefail
cd "$(dirname "$0")/.."

tag="${1:-}"
if [[ ! "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "usage: $0 vX.Y.Z   (a released version, e.g. v1.0.0)" >&2
  exit 2
fi

history=.deploy/history
mkdir -p .deploy
touch "$history"
compose=(docker compose -p carhub-staging --env-file .env.staging --env-file .env.deploy
         -f compose.yaml -f compose.staging.yaml)
log() { echo "[$(date +%H:%M:%S)] $*"; }

# Last version that passed its health checks, other than the one given.
last_healthy_except() { awk -v skip="$1" '$3 == "healthy" && $2 != skip { v = $2 } END { print v }' "$history"; }

# First deployment on this machine: create .env.staging with random secrets.
if [[ ! -f .env.staging ]]; then
  cp .env.staging.example .env.staging
  for key in DB_PASSWORD MYSQL_ROOT_PASSWORD JWT_SECRET GRAFANA_ADMIN_PASSWORD; do
    sed -i "s/^$key=\$/$key=$(openssl rand -hex 24)/" .env.staging
  done
  log "created .env.staging with random secrets (ignored by Git)"
fi
port=$(sed -n 's/^HTTP_PORT=//p' .env.staging)
port=${port:-8090}

previous=$(last_healthy_except "$tag")
current=$(sed -n 's/^IMAGE_TAG=//p' .env.deploy 2>/dev/null || true)
log "deploying $tag to staging (in service: ${current:-nothing}, last healthy: ${previous:-none})"
start=$(date +%s)

# The version is a variable: changing it never touches a Compose file (Workshop 5).
printf 'IMAGE_TAG=%s\n' "$tag" > .env.deploy

# Pull first: an unknown tag fails here, before anything that runs is touched.
if ! "${compose[@]}" pull --quiet cars-api users-api frontend; then
  log "cannot pull $tag: does this version exist on ghcr.io? (private images need: docker login ghcr.io)"
  if [[ -n "$current" ]]; then printf 'IMAGE_TAG=%s\n' "$current" > .env.deploy; fi
  exit 1
fi

# Never build: staging runs the published image. "up" itself can fail when a container
# becomes unhealthy, which the health checks below then report.
"${compose[@]}" up -d --no-build --remove-orphans || log "docker compose up reported an error"

healthy=1
for path in /health /health/cars /health/users; do
  if ! ./scripts/wait-healthy.sh "http://localhost:$port$path" 24 5; then
    healthy=0
    break
  fi
done

if [[ $healthy -eq 1 ]]; then
  echo "$(date -Iseconds) $tag healthy" >> "$history"
  log "STAGING HEALTHY: $tag in service on http://localhost:$port ($(( $(date +%s) - start )) s)"
  exit 0
fi

echo "$(date -Iseconds) $tag failed" >> "$history"
log "STAGING UNHEALTHY: $tag"
"${compose[@]}" ps -a
log "last log lines (look for the first useful error):"
"${compose[@]}" logs --tail=25 --no-log-prefix cars-api users-api frontend 2>&1 | tail -60

if [[ "${AUTO_ROLLBACK:-0}" == "1" && -n "$previous" ]]; then
  log "AUTO_ROLLBACK=1: going back to $previous"
  ./scripts/rollback.sh "$previous" || true
fi
exit 1
