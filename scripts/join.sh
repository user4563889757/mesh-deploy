#!/usr/bin/env bash
# Cluster membership helper: no ipfs-cluster-ctl needed, just curl + the REST API.
set -uo pipefail

API="${MESH_CLUSTER_API:-http://127.0.0.1:9094}"
cmd="${1:-info}"

usage() {
  cat <<'USAGE'
usage: join.sh <command>

commands:
  info                 show this node's cluster peer id and addresses
  peers                list peers known to this node
  add <multiaddr|id>   add a peer, e.g. /dns4/host/tcp/9096/p2p/12D3Koo...
  secret               print the cluster secret from .env (share only with operators you trust)
USAGE
}

die() { echo "join: $*" >&2; exit 1; }
need_api() { curl -sf --max-time 5 "$API/id" >/dev/null || die "cluster API unreachable at $API"; }

case "$cmd" in
  -h|--help|help) usage; exit 0 ;;
  info)
    need_api
    curl -s --max-time 5 "$API/id" | python3 -c '
import json,sys
d=json.load(sys.stdin)
print("peer id :", d.get("id"))
for a in d.get("addresses", []):
    print("address :", a)
print("peers   :", len(d.get("cluster_peers", [])))
'
    ;;
  peers)
    need_api
    curl -s --max-time 5 "$API/peers" | python3 -c '
import json,sys
d=json.load(sys.stdin)
rows = d if isinstance(d, list) else [d]
for p in rows:
    print(p.get("id"), p.get("peername") or "", " ".join(p.get("addresses") or []))
'
    ;;
  add)
    target="${2:-}"
    [ -n "$target" ] || die "add needs a multiaddr or peer id"
    need_api
    peer="${target##*/p2p/}"
    code=$(curl -s -o /tmp/mesh-join.out -w '%{http_code}' --max-time 10 \
      -H 'Content-Type: application/json' -d "{\"peer_id\":\"$peer\"}" "$API/peers")
    if [ "$code" = "200" ] || [ "$code" = "204" ]; then
      echo "join: added $peer"
    else
      die "add failed ($code): $(head -c 200 /tmp/mesh-join.out)"
    fi
    ;;
  secret)
    [ -f .env ] || die ".env not found; run install.sh first"
    grep -m1 '^CLUSTER_SECRET=' .env | cut -d= -f2-
    ;;
  *) usage; exit 2 ;;
esac
