#!/usr/bin/env bash
# Enable or disable basic auth on the cluster REST API (port 9094).
set -uo pipefail

usage() {
  cat <<'USAGE'
usage: cluster-auth.sh [--disable] [--user USER] [--password PASS] [--init]

Patches api.restapi.basic_auth_credentials in the cluster service.json and
restarts the cluster service. Credentials default to CLUSTER_USER and
CLUSTER_PASSWORD from the environment or .env (install.sh writes them).

  --disable   clear the credentials (API becomes unauthenticated)
  --user      REST username   (default: $CLUSTER_USER)
  --password  REST password   (default: $CLUSTER_PASSWORD)
  --init      generate CLUSTER_USER/CLUSTER_PASSWORD into .env when missing

Config file: $MESH_CLUSTER_CONFIG if set (docker-free install), otherwise
./data/cluster/service.json.
USAGE
}

MODE=enable
USER_ARG=""
PASS_ARG=""
INIT=0
while [ $# -gt 0 ]; do
  case "$1" in
    enable) MODE=enable; shift ;;
    --enable) MODE=enable; shift ;;
    --disable) MODE=disable; shift ;;
    disable) MODE=disable; shift ;;
    --user) USER_ARG="${2:-}"; shift 2 ;;
    --password) PASS_ARG="${2:-}"; shift 2 ;;
    --init) INIT=1; shift ;;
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

if [ "$MODE" = enable ] && [ "$INIT" = 1 ]; then
  if [ -z "$USER_NAME" ]; then USER_NAME="mesh"; fi
  if [ -z "$PASS" ]; then
    PASS="$(python3 -c 'import secrets; print(secrets.token_hex(16))')" || die "could not generate a password"
  fi
  U="$USER_NAME" P="$PASS" python3 - <<'PY' || die "could not update .env"
import os, pathlib
p = pathlib.Path(".env")
lines = p.read_text().splitlines() if p.exists() else []
for key, val in (("CLUSTER_USER", os.environ["U"]), ("CLUSTER_PASSWORD", os.environ["P"])):
    out, done = [], False
    for ln in lines:
        if ln.startswith(key + "="):
            if done:
                continue
            done = True
            out.append(key + "=" + val)
        else:
            out.append(ln)
    if not done:
        out.append(key + "=" + val)
    lines = out
p.write_text("\n".join(lines) + "\n")
p.chmod(0o600)
PY
  echo "cluster-auth: CLUSTER_USER/CLUSTER_PASSWORD present in .env"
fi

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
    creds = {os.environ["USER_NAME"]: os.environ["PASS"]}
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
