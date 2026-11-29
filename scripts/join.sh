#!/usr/bin/env bash
# Cluster membership helper: no ipfs-cluster-ctl needed, just curl + the REST API.
set -uo pipefail

API="${MESH_CLUSTER_API:-http://127.0.0.1:9094}"
cmd="${1:-info}"

# Optional basic auth, set by scripts/cluster-auth.sh.
AUTH=()
if [ -z "${CLUSTER_USER:-}" ] && [ -f .env ]; then
  set -a
  # shellcheck disable=SC1091
  . ./.env
  set +a
fi
if [ -n "${CLUSTER_USER:-}" ] && [ -n "${CLUSTER_PASSWORD:-}" ]; then
  AUTH=(-u "$CLUSTER_USER:$CLUSTER_PASSWORD")
fi

usage() {
  cat <<'USAGE'
usage: join.sh <command>

commands:
  info                 show this node's cluster peer id and addresses
  peers                list peers known to this node
  add <multiaddr>      join a peer by patching cluster.peer_addresses, e.g. /ip4/1.2.3.4/tcp/9096/p2p/12D3Koo...
  invite               print this node's shareable multiaddr
  secret               print the cluster secret from .env (share only with operators you trust)
USAGE
}

die() { echo "join: $*" >&2; exit 1; }
need_api() { curl -sf --max-time 5 ${AUTH[@]+"${AUTH[@]}"} "$API/id" >/dev/null || die "cluster API unreachable at $API"; }

# ipfs-cluster 1.x has no "peers add" endpoint (POST /peers returns
# "failed to find any peer in table"). Membership is bootstrapped from
# cluster.peer_addresses in service.json, so patch that and restart.
patch_json() { # $1 service.json path, $2 multiaddr
  python3 "$(dirname "$0")/patch-peers.py" "$1" "$2"
}

case "$cmd" in
  -h|--help|help) usage; exit 0 ;;
  info)
    need_api
    curl -s --max-time 5 ${AUTH[@]+"${AUTH[@]}"} "$API/id" | python3 -c '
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
    curl -s --max-time 5 ${AUTH[@]+"${AUTH[@]}"} "$API/peers" | python3 -c '
import json,sys
d=json.load(sys.stdin)
rows = d if isinstance(d, list) else [d]
for p in rows:
    print(p.get("id"), p.get("peername") or "", " ".join(p.get("addresses") or []))
'
    ;;
  add)
    target="${2:-}"
    [ -n "$target" ] || die "add needs a multiaddr, e.g. /ip4/1.2.3.4/tcp/9096/p2p/12D3Koo..."
    case "$target" in */p2p/*) ;; *) die "multiaddr must end with /p2p/<peer-id>" ;; esac
    cfg="${MESH_CLUSTER_CONFIG:-data/cluster/service.json}"
    [ -f "$cfg" ] || die "cluster config not found at $cfg (start the stack once)"
    patch_json "$cfg" "$target" || die "could not patch $cfg"
    if [ -z "${MESH_CLUSTER_CONFIG:-}" ] && [ -n "$(docker compose ps -q cluster 2>/dev/null)" ]; then
      docker compose restart cluster >/dev/null || die "cluster restart failed"
      echo "join: peer_addresses updated; cluster restarted"
    else
      echo "join: peer_addresses updated; restart the cluster service to connect"
    fi
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      sleep 3
      n=$(curl -s --max-time 5 ${AUTH[@]+"${AUTH[@]}"} "$API/id" | python3 -c 'import json,sys;print(len(json.load(sys.stdin).get("cluster_peers",[])))' 2>/dev/null || echo 0)
      [ "${n:-0}" -ge 2 ] && { echo "join: now seeing $n peers"; exit 0; }
    done
    echo "join: still seeing 1 peer; check that $target is reachable on tcp/9096" >&2
    exit 1
    ;;
  invite)
    need_api
    curl -s --max-time 5 ${AUTH[@]+"${AUTH[@]}"} "$API/id" | python3 -c '
import json, sys
d = json.load(sys.stdin)
pid = d.get("id")
addrs = [a for a in d.get("addresses", []) if "/tcp/9096" in a and "127.0.0.1" not in a and "::1" not in a]
if not addrs:
    sys.exit("no public address; set announce_multiaddress in service.json")
for a in addrs:
    print(a + "/p2p/" + str(pid))
'
    ;;
  secret)
    [ -f .env ] || die ".env not found; run install.sh first"
    grep -m1 '^CLUSTER_SECRET=' .env | cut -d= -f2-
    ;;
  *) usage; exit 2 ;;
esac
