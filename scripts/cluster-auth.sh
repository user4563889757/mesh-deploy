#!/usr/bin/env bash
# Enable or disable basic auth on the cluster REST API (port 9094).
set -uo pipefail

usage() {
  cat <<'USAGE'
usage: cluster-auth.sh [--disable] [--user USER] [--password PASS]

Patches restapi.basic_auth_credentials in the cluster service.json and
restarts the cluster service. Credentials default to CLUSTER_USER and
CLUSTER_PASSWORD from the environment or .env (install.sh writes them).

  --disable   clear the credentials (API becomes unauthenticated)
  --user      REST username   (default: $CLUSTER_USER)
  --password  REST password   (default: $CLUSTER_PASSWORD)

Config file: $MESH_CLUSTER_CONFIG if set (docker-free install), otherwise
./data/cluster/service.json.
USAGE
}

MODE=enable
USER_ARG=""
PASS_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    enable) MODE=enable; shift ;;
    --enable) MODE=enable; shift ;;
    --disable) MODE=disable; shift ;;
    disable) MODE=disable; shift ;;
    --user) USER_ARG="${2:-}"; shift 2 ;;
    --password) PASS_ARG="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "cluster-auth: unknown option $1" >&2; usage >&2; exit 2 ;;
  esac
done

die() { echo "cluster-auth: $*" >&2; exit 1; }

if [ -f .env ]; then
  set -a
  # shellcheck disable=SC1091
  . ./.env
  set +a
fi

USER_NAME="${USER_ARG:-${CLUSTER_USER:-}}"
PASS="${PASS_ARG:-${CLUSTER_PASSWORD:-}}"
CONFIG="${MESH_CLUSTER_CONFIG:-./data/cluster/service.json}"

[ -f "$CONFIG" ] || die "config not found: $CONFIG (start the stack once first)"

if [ "$MODE" = enable ]; then
  [ -n "$USER_NAME" ] || die "no username (set CLUSTER_USER or pass --user)"
  [ -n "$PASS" ] || die "no password (set CLUSTER_PASSWORD or pass --password)"
fi

MODE="$MODE" USER_NAME="$USER_NAME" PASS="$PASS" CONFIG="$CONFIG" python3 - <<'PY' || exit 1
import json, os

path = os.environ["CONFIG"]
with open(path) as fh:
    cfg = json.load(fh)

if os.environ["MODE"] == "enable":
    creds = {"username": os.environ["USER_NAME"], "password": os.environ["PASS"]}
    note = "basic auth enabled for %s" % os.environ["USER_NAME"]
else:
    creds = None
    note = "basic auth disabled"

api = cfg.setdefault("api", {}).setdefault("restapi", {})
api["basic_auth_credentials"] = creds
with open(path, "w") as fh:
    json.dump(cfg, fh, indent=2)
    fh.write("\n")
print("cluster-auth: " + note)
PY

if [ -n "${MESH_CLUSTER_CONFIG:-}" ]; then
  echo "cluster-auth: restart the cluster service to apply"
else
  docker compose restart cluster >/dev/null || die "cluster restart failed"
  echo "cluster-auth: cluster restarted"
fi
