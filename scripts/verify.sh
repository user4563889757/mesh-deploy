#!/usr/bin/env bash
# Run every gate CI runs, locally. Usage: scripts/verify.sh
set -euo pipefail
cd "$(dirname "$0")/.."

step() { printf '\n== %s\n' "$*"; }
need() { command -v "$1" >/dev/null 2>&1 || { printf 'missing tool: %s\n' "$1" >&2; exit 1; }; }

step "shell syntax"
for f in install.sh scripts/*.sh; do bash -n "$f"; done

step "shellcheck"
need shellcheck
shellcheck install.sh scripts/*.sh

step "python syntax"
python3 -m py_compile scripts/ledger.py

step "python tests"
python3 -m unittest discover -s scripts -p 'test_*.py'

step "compose config"
docker compose config -q
docker compose -f docker-compose.lite.yml config -q

step "hadolint"
need hadolint
hadolint cli/Dockerfile

step "cli: typecheck, lint, test"
(cd cli && { npm ci --silent || npm install --silent; } >/dev/null && npm run -s typecheck && npm run -s lint && npm run -s build && npm test --silent)

step "secrets"
need gitleaks
gitleaks detect --no-banner --redact -c .gitleaks.toml

step "semgrep"
need semgrep
semgrep --config .semgrep/mesh.yml --error --quiet cli/src

step "npm audit"
(cd cli && npm audit --audit-level=high)

printf '\nverify: all gates passed\n'
