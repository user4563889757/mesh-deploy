#!/usr/bin/env bash
# Point git at the repo's tracked hooks. Usage: scripts/install-hooks.sh
set -euo pipefail
cd "$(dirname "$0")/.."
git config core.hooksPath .githooks
chmod +x .githooks/* 2>/dev/null || true
printf 'hooks installed: core.hooksPath=.githooks\n'
