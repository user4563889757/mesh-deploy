#!/usr/bin/env bash
# ouro node installer. Run ./install.sh --help for the options.
set -euo pipefail

REPO_URL="${MESH_REPO_URL:-https://github.com/user4563889757/mesh-deploy.git}"
REPO_REF="${MESH_REPO_REF:-master}"
DIR="."
PORT=80
SECRET="${CLUSTER_SECRET:-}"
DOMAIN="${MESH_DOMAIN:-}"
START=1
STORAGE="50GB"
JOIN=""

usage() {
  cat <<'USAGE'
./install.sh [options]

  --dir DIR          install location (default: .)
  --port N           public HTTP port (default: 80)
  --domain NAME      domain for automatic HTTPS (default: none, plain HTTP)
  --storage SIZE     IPFS repo cap (default: 50GB)
  --join MULTIADDR   join an existing cluster after start
  --secret HEX       cluster secret (default: generated)
  --no-start         prepare the host but do not start the stack
  -h, --help         show this help

Environment: MESH_REPO_REF=<tag> installs a release instead of master.
USAGE
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dir) DIR="$2"; shift 2 ;;
    --port) PORT="$2"; shift 2 ;;
    --secret) SECRET="$2"; shift 2 ;;
    --domain) DOMAIN="$2"; shift 2 ;;
    --storage) STORAGE="$2"; shift 2 ;;
    --join) JOIN="$2"; shift 2 ;;
    --no-start) START=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

say() { printf '  %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

say "checking prerequisites"
if ! command -v docker >/dev/null; then
  say "docker is required; install it for this system:"
  if command -v apt-get >/dev/null; then
    say "  Debian/Ubuntu: curl -fsSL https://get.docker.com | sh"
  elif command -v dnf >/dev/null; then
    say "  Fedora/RHEL:   sudo dnf install docker-ce && sudo systemctl enable --now docker"
  elif command -v pacman >/dev/null; then
    say "  Arch:          sudo pacman -S docker docker-compose && sudo systemctl enable --now docker"
  elif command -v zypper >/dev/null; then
    say "  openSUSE:      sudo zypper install docker docker-compose && sudo systemctl enable --now docker"
  elif command -v apk >/dev/null; then
    say "  Alpine:        sudo apk add docker docker-cli-compose && sudo rc-update add docker"
  else
    say "  see https://docs.docker.com/engine/install/"
  fi
  die "install Docker, then re-run this script"
fi
if docker compose version >/dev/null 2>&1; then
  DC="docker compose"
elif command -v docker-compose >/dev/null; then
  DC="docker-compose"
else
  die "docker compose v2 is required"
fi
docker info >/dev/null 2>&1 || die "docker daemon is not running or not reachable"
say "docker ok"

port_busy() {
  local p="$1"
  if command -v ss >/dev/null 2>&1; then
    ss -ltn "sport = :$p" 2>/dev/null | grep -q LISTEN
  elif command -v lsof >/dev/null 2>&1; then
    lsof -nP -iTCP:"$p" -sTCP:LISTEN >/dev/null 2>&1
  elif command -v netstat >/dev/null 2>&1; then
    netstat -an 2>/dev/null | grep -q "[.:]$p .*LISTEN"
  else
    return 1
  fi
}

# These are the ports the stack always publishes. $PORT covers the gateway,
# and 8080 is kubo's raw gateway (hence the conflict with --port 8080).
for p in 443 4001 8080 9094 9096 "$PORT"; do
  if port_busy "$p"; then
    die "port $p is already in use"
  fi
done
say "ports free"

mkdir -p "$DIR"
cd "$DIR"
if [ ! -f docker-compose.yml ]; then
  command -v git >/dev/null || die "git is required to fetch mesh-deploy"
  say "fetching mesh-deploy into $(pwd)"
  git clone --depth 1 --branch "$REPO_REF" "$REPO_URL" . >/dev/null 2>&1 || die "clone failed: $REPO_URL ($REPO_REF)"
fi

if [ -z "$SECRET" ]; then
  SECRET="$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')"
fi
if [ -f .env ]; then
  say "keeping existing .env"
else
  RUSER="mesh"
  RPASS="$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')"
  umask 077
  {
    printf 'CLUSTER_SECRET=%s\n' "$SECRET"
    printf 'MESH_HTTP_PORT=%s\n' "$PORT"
    printf 'CLUSTER_USER=%s\n' "$RUSER"
    printf 'CLUSTER_PASSWORD=%s\n' "$RPASS"
    printf 'MESH_DOMAIN=%s\n' "$DOMAIN"
    printf 'MESH_STORAGE_MAX=%s\n' "$STORAGE"
    printf 'MESH_GC_INTERVAL=%s\n' "21600"
  } > .env
  say "wrote .env (mode 600, includes cluster REST credentials)"
fi

mkdir -p yggdrasil
if [ ! -s yggdrasil/yggdrasil.conf ]; then
  say "generating yggdrasil config"
  docker run --rm ghcr.io/yggdrasil-network/yggdrasil-go:v0.5.15 \
    -genconf > yggdrasil/yggdrasil.conf 2>/dev/null \
    || die "yggdrasil genconf failed"
fi
say "yggdrasil config ready"

if [ "$START" -eq 1 ]; then
  # Yggdrasil needs /dev/net/tun; Docker Desktop on macOS and Windows has none.
  PROFILES=()
  if [ "$(uname -s)" = "Linux" ] && [ -c /dev/net/tun ]; then
    PROFILES=(--profile yggdrasil)
  else
    say "yggdrasil disabled: no TUN device on this host"
  fi
  say "starting services (first pull can take a few minutes)"
  $DC ${PROFILES[@]+"${PROFILES[@]}"} up -d

  say "waiting for the gateway"
  ok=0
  for _ in $(seq 1 60); do
    code="$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/healthz" 2>/dev/null || true)"
    if [ "$code" = 200 ] || [ "$code" = 308 ]; then
      ok=1; break
    fi
    sleep 2
  done
  if [ "$ok" -eq 1 ]; then
    say "gateway is up"
  else
    say "gateway did not answer yet: $DC logs caddy"
  fi

  say "enabling cluster REST authentication"
  if ./scripts/cluster-auth.sh --init >/dev/null 2>&1; then
    say "cluster REST requires basic auth (credentials in .env)"
  else
    say "cluster REST auth not enabled (see scripts/cluster-auth.sh --help)"
  fi
  if [ -n "$JOIN" ]; then
    say "joining the swarm"
    ./scripts/join.sh add "$JOIN" || say "join failed; retry later: ./scripts/join.sh add $JOIN"
  fi
fi

cat <<TIP

ouro node ready.

  dashboard : $DC ps
  logs      : $DC logs -f ipfs-cluster
  cluster   : docker exec ipfs-cluster ipfs-cluster-ctl peers ls
  gateway   : http://127.0.0.1:$PORT/ipfs/<cid>/

Next: point the CLI at this node with mesh.config.json, then
  npx ouro-publish ./site

TIP
