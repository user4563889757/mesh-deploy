#!/usr/bin/env bash
# Print a one-screen health summary for this mesh node. Read-only.
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
# shellcheck source=/dev/null
if [ -f .env ]; then set -a; . ./.env; set +a; fi

API="${MESH_CLUSTER_API:-http://127.0.0.1:9094}"
IPFS="${MESH_IPFS_API:-http://127.0.0.1:5001}"
PORT="${MESH_HTTP_PORT:-80}"
AUTH=()
if [ -n "${CLUSTER_USER:-}" ] && [ -n "${CLUSTER_PASSWORD:-}" ]; then
  AUTH=(-u "$CLUSTER_USER:$CLUSTER_PASSWORD")
fi
fails=0

say() { printf '%-14s %s\n' "$1" "$2"; }
bad() { fails=$((fails + 1)); say "$1" "$2"; }

if command -v docker >/dev/null 2>&1; then
  running=$(docker compose ps --status running --format '{{.Service}}' 2>/dev/null | tr '\n' ' ')
  missing=""
  for svc in ipfs caddy cluster gc; do
    printf '%s\n' "$running" | grep -qw "$svc" || missing="$missing $svc"
  done
  if [ -n "$missing" ]; then
    bad "containers" "missing:${missing} (run: docker compose up -d)"
  else
    say "containers" "$running"
  fi
else
  bad "containers" "docker not found"
fi

gw=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/healthz" 2>/dev/null || true)
if [ "$gw" = "200" ] || [ "$gw" = "308" ]; then say "gateway" "http $gw on :$PORT"; else bad "gateway" "http ${gw:-none} on :$PORT"; fi

id_json=$(curl -s ${AUTH[@]+"${AUTH[@]}"} --max-time 5 "$API/id" 2>/dev/null || true)
if [ -n "$id_json" ]; then
  say "cluster" "$(printf '%s' "$id_json" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(d.get("id","?"),"|",d.get("version","?"))' 2>/dev/null || echo ok)"
else
  bad "cluster" "no answer from $API"
fi

peers=$(curl -s ${AUTH[@]+"${AUTH[@]}"} --max-time 5 "$API/peers" 2>/dev/null | python3 -c 'import json,sys;print(len(json.load(sys.stdin)))' 2>/dev/null || echo 0)
say "peers" "$peers"

pins=$(curl -s ${AUTH[@]+"${AUTH[@]}"} --max-time 10 "$API/pins?limit=0" 2>/dev/null | python3 -c 'import json,sys;print(sum(1 for _ in sys.stdin))' 2>/dev/null || echo 0)
say "pins" "$pins"

max=$(curl -s -X POST --max-time 5 "$IPFS/api/v0/config?arg=Datastore.StorageMax" 2>/dev/null | python3 -c 'import json,sys;print(json.load(sys.stdin).get("Value",""))' 2>/dev/null || true)
say "storage max" "${max:-unknown}"

df=$(curl -s -X POST --max-time 5 "$IPFS/api/v0/repo/stat" 2>/dev/null | python3 -c 'import json,sys;d=json.load(sys.stdin);print(round(d.get("RepoSize",0)/1048576,1),"MiB")' 2>/dev/null || true)
say "repo size" "${df:-unknown}"

if [ "$fails" -eq 0 ]; then echo "status: ok"; else echo "status: $fails problem(s)"; fi
exit "$((fails > 0))"
