#!/usr/bin/env bash
# Cut a release: bump cli/package.json, build, tag.
# Usage: ./scripts/release.sh 0.2.0
set -euo pipefail
cd "$(dirname "$0")/.."

ver="${1:-}"
case "$ver" in
  ''|*[!0-9.]*) echo "usage: $0 <version>  e.g. $0 0.2.0" >&2; exit 2 ;;
esac

python3 - "$ver" <<'PY'
import json, sys
p = "cli/package.json"
d = json.load(open(p))
d["version"] = sys.argv[1]
open(p, "w").write(json.dumps(d, indent=2) + "\n")
PY

(cd cli && npx tsc -p tsconfig.json)
python3 -m py_compile scripts/ledger.py
for f in install.sh scripts/*.sh; do bash -n "$f"; done
docker compose config -q

git add -A
git commit -q -m "Release v$ver"
git tag -a "v$ver" -m "mesh-deploy v$ver"
echo "tagged v$ver — push with: git push --follow-tags"
