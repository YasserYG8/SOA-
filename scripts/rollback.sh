#!/usr/bin/env bash
# Puts the previous healthy version back in service on staging.
# Nothing is rebuilt: the old image already exists in the registry and was already tested.
# Rebuilding during an incident would add an unknown at the worst moment (Workshop 5).
#
# Usage: ./scripts/rollback.sh             last healthy version other than the one in service
#        ./scripts/rollback.sh vX.Y.Z      a given version
# Exit code: 0 when the restored version is healthy, 1 otherwise.
set -euo pipefail
cd "$(dirname "$0")/.."

history=.deploy/history
current=$(sed -n 's/^IMAGE_TAG=//p' .env.deploy 2>/dev/null || true)
target="${1:-}"
if [[ -z "$target" && -f "$history" ]]; then
  target=$(awk -v skip="$current" '$3 == "healthy" && $2 != skip { v = $2 } END { print v }' "$history")
fi
if [[ -z "$target" ]]; then
  echo "[ROLLBACK] no previous healthy version in $history" >&2
  exit 1
fi

echo "[$(date +%H:%M:%S)] ROLLBACK: ${current:-nothing} -> $target (reusing the published image, no rebuild)"
start=$(date +%s)
# AUTO_ROLLBACK=0: if the old version fails too, stop here instead of looping.
if AUTO_ROLLBACK=0 ./scripts/deploy.sh "$target"; then
  echo "[$(date +%H:%M:%S)] ROLLBACK DONE: $target healthy again after $(( $(date +%s) - start )) s"
  exit 0
fi
echo "[$(date +%H:%M:%S)] ROLLBACK FAILED: $target is not healthy either" >&2
exit 1
