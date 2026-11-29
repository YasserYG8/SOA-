#!/usr/bin/env bash
# Checks that the repository is in a state that can be merged and delivered.
# Exit code: 0 when every check passes, 1 when at least one fails.
# The CI pipeline runs it on every pull request and trusts only this exit code (Workshop 2).
#
# Usage: ./scripts/check-project.sh
#   ALLOW_DIRTY=1 ./scripts/check-project.sh   skips the "no uncommitted change" check
set -u

cd "$(dirname "$0")/.." || exit 1

errors=0
ok()   { echo "[OK]    $*"; }
fail() { echo "[FAIL]  $*" >&2; errors=$((errors + 1)); }
skip() { echo "[SKIP]  $*"; }

echo "[CHECK] CarHub"

# 1. The files the project cannot work without.
required=(
  README.md .gitignore .gitattributes .env.example .env.staging.example
  compose.yaml compose.dev.yaml compose.staging.yaml
  .github/workflows/ci.yml .github/workflows/release.yml
  cars_proj/pom.xml users_proj/pom.xml cars-frontend/package.json cars-frontend/package-lock.json
  scripts/check-project.sh scripts/wait-healthy.sh scripts/deploy.sh scripts/rollback.sh scripts/traffic.sh
  cars_proj/Dockerfile cars_proj/.dockerignore
  users_proj/Dockerfile users_proj/.dockerignore
  cars-frontend/Dockerfile cars-frontend/.dockerignore cars-frontend/nginx/default.conf.template
  cars-frontend/nginx/security-headers.conf
  monitoring/prometheus/prometheus.yml monitoring/prometheus/alerts.yml
  monitoring/grafana/provisioning/datasources/prometheus.yml
  monitoring/grafana/provisioning/dashboards/carhub.yml monitoring/grafana/dashboards/carhub.json
)
for file in "${required[@]}"; do
  if [[ -f "$file" ]]; then ok "file present: $file"; else fail "file missing: $file"; fi
done

# 2. No real .env file in Git: a pushed secret is a leaked secret.
if git ls-files | grep -Eq '(^|/)\.env$'; then
  fail "a .env file is tracked by Git (git rm --cached <file>, then change the secret)"
else
  ok "no .env file tracked"
fi

# 3. The template must stay a template: every secret line is empty.
for template in .env.example .env.staging.example; do
  filled=$(grep -E '^(JWT_SECRET|MAIL_PASSWORD|DB_PASSWORD|MYSQL_ROOT_PASSWORD|GRAFANA_ADMIN_PASSWORD)=.+' "$template" || true)
  if [[ -n "$filled" ]]; then
    fail "$template contains a value: $filled"
  else
    ok "$template has no secret value"
  fi
done

# 4. Scripts must be executable and use LF line endings, or Linux cannot run them.
while IFS= read -r script; do
  mode=$(git ls-files -s -- "$script" | cut -c1-6)
  if [[ "$mode" == "100755" ]]; then
    ok "executable in Git: $script"
  else
    fail "not executable in Git: $script (git update-index --chmod=+x $script)"
  fi
  if grep -q $'\r' "$script"; then
    fail "CRLF line endings: $script"
  fi
done < <(git ls-files 'scripts/*.sh')

# 5. No conflict marker left behind after a merge.
if git grep -nE '^(<<<<<<<|>>>>>>>) ' -- . ':!scripts/check-project.sh' >/dev/null; then
  fail "conflict markers found: git grep -nE '^(<<<<<<<|>>>>>>>) '"
else
  ok "no conflict marker"
fi

# 6. Every change is committed (Workshop 2 challenge). Untracked files are ignored on purpose.
if [[ "${ALLOW_DIRTY:-0}" == "1" ]]; then
  skip "uncommitted changes (ALLOW_DIRTY=1)"
elif [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  fail "uncommitted changes in tracked files (git status)"
else
  ok "working tree clean"
fi

# 7. The Compose file is valid YAML that Compose understands.
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
  if docker compose -f compose.yaml -f compose.dev.yaml --profile debug --profile monitoring config --quiet 2>/dev/null; then
    ok "docker compose config"
  else
    fail "docker compose config reports an error (run it to see the message)"
  fi
  # Staging requires real values: check the file with placeholders.
  if IMAGE_TAG=v0.0.0 DB_PASSWORD=x MYSQL_ROOT_PASSWORD=x JWT_SECRET=x      docker compose -f compose.yaml -f compose.staging.yaml --profile monitoring config --quiet 2>/dev/null; then
    ok "docker compose config (staging)"
  else
    fail "staging compose config reports an error"
  fi
else
  skip "docker compose not installed"
fi

if [[ $errors -gt 0 ]]; then
  echo "[RESULT] $errors check(s) failed" >&2
  exit 1
fi
echo "[RESULT] all checks passed"
exit 0
