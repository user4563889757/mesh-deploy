<p align="center"><img src="site/logo.svg" width="96" alt="ouro logo"></p>

# ouro

**ouro** (from *ouroboros*) is the new name for this project. The GitHub repo and
the shell/`.env` variables still use `mesh-deploy` / `MESH_*` for compatibility:
the CLI answers to both `ouro` and `mesh-deploy`, and reads `OURO_CLUSTER_API` /
`OURO_IPFS_API` before falling back to the older `MESH_*` names.

Publish static sites to a swarm of volunteer nodes instead of one cloud account.
Content is addressed by CID, served over IPFS by any node that has it, and can be
reached through Handshake or ENS names you already own.

Two halves:

| Half | What it is | Who runs it |
| --- | --- | --- |
| **Node** | Docker stack: kubo (IPFS), ipfs-cluster, Caddy gateway, Yggdrasil mesh | volunteers |
| **CLI** | `ouro ./site` — build, pin, publish, name | site owners |

No accounts, no API keys, no billing. A node is ~4 containers and a port.

## Run a node

One line. Docker is the only prerequisite — if it is missing, the installer
prints the exact command for your distribution, then you re-run the same line.

Linux and macOS:

```sh
curl -fsSL https://raw.githubusercontent.com/user4563889757/mesh-deploy/master/install.sh | sh
```

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/user4563889757/mesh-deploy/master/install.ps1 | iex
```

The installer checks Docker and the Compose v2 plugin, refuses to continue if
any port the stack publishes (443, 4001, 8080, 9094, 9096 and the gateway port)
is already taken, generates a cluster secret and a Yggdrasil keypair, then
starts everything and waits for the gateway to answer. The Yggdrasil container
starts only on Linux hosts with `/dev/net/tun`; the rest of the stack runs
anywhere Docker does.

Useful flags: `--dir <path>` (install location, default `./mesh-deploy`),
`--port <n>` (public HTTP port, default 80), `--no-start`, `--secret <hex>`.
Set `MESH_REPO_REF=v0.2.0` to install a tagged release instead of `master`.

Once it is up:

```sh
docker compose ps
docker compose logs -f cluster
docker compose exec cluster ipfs-cluster-ctl peers ls
curl http://127.0.0.1/healthz
```

A site is then reachable at `http://<your-host>/ipfs/<cid>/` and, once published,
`http://<your-host>/ipns/<name>/`. The cluster and kubo admin ports (9094, 5001,
8080) are bound to 127.0.0.1 on purpose; only 4001, 9096 and the gateway are public.

Join an existing cluster with `scripts/join.sh` (curl only, no extra binaries):

```sh
./scripts/join.sh info    # this node's peer id and addresses
./scripts/join.sh add /dns4/<host>/tcp/9096/p2p/<peerid>
./scripts/join.sh peers   # who this node can see
./scripts/join.sh secret  # print CLUSTER_SECRET to share with a new node
```

New nodes must use the same `CLUSTER_SECRET`; pass `--secret <hex>` to
`install.sh` or copy the value into `.env` before starting.

`install.sh` also enables basic auth on the cluster REST API and stores
`CLUSTER_USER` / `CLUSTER_PASSWORD` in `.env`; `join.sh` and the CLI pick them
up automatically. Manage it with `scripts/cluster-auth.sh` (`--disable` to turn
it off, `--user/--password` to set your own, `--init` to generate missing
credentials into `.env`).

`add` does not use a REST endpoint: ipfs-cluster 1.x has no `peers add`
(`POST /peers` answers "failed to find any peer in table"). It writes the
multiaddr into `cluster.peer_addresses` in the cluster's `service.json` and
restarts the service, then waits up to 30 s for `peers` to show two nodes.
The join must be reachable on tcp/9096 — publish that port on the other node
and use its public address, not a container-local one.

## Deploy a site

```sh
npx ouro-publish ./site --name docs.example
```

What it does:

1. builds the site (runs `build` from `mesh.config.json`, or uses the folder as-is)
2. uploads it to the cluster REST API and pins it (kubo fallback if no cluster)
3. prints the CID and the gateway URLs
4. publishes the CID to IPNS (`ipfs name publish`)
5. if `naming` is configured, points a Handshake or ENS name at the content hash

Dry run with `--dry-run`; skip a step with `--no-publish` / `--no-name`.

### Deploy from another machine (no Docker)

The CLI only talks HTTP, so you can run it on a laptop and point it at a remote
node — no Docker or Go toolchain needed:

```sh
MESH_CLUSTER_API=http://node.example:9094 \
MESH_IPFS_API=http://node.example:5001 \
CLUSTER_USER=mesh CLUSTER_PASSWORD=... \
npx ouro-publish ./site
```

Equivalent flags: `--cluster <url>`, `--ipfs <url>`. Precedence is
flag > `mesh.config.json` > environment > default. Keep 9094 and 5001 off the
public internet — publish them through an SSH tunnel or a private network
(WireGuard, Yggdrasil) and give the cluster API credentials (see `install.sh`).

## Custom domain and HTTPS

By default the gateway answers plain HTTP on `MESH_HTTP_PORT` (80). Give the node a
domain and Caddy fetches and renews a certificate automatically:

```sh
./install.sh --domain cdn.example.com     # writes MESH_DOMAIN into .env
```

Point the domain's A/AAAA record at the node first, and make sure 80, 443 and
443/udp are reachable from the internet. Caddy then serves HTTPS on 443 and
redirects plain HTTP to it; `caddy/Caddyfile` reads `{$MESH_DOMAIN::80}`, so an
empty value keeps the previous plain-HTTP behaviour. Set `MESH_DOMAIN=` in `.env`
and `docker compose up -d caddy` to go back.

## Configuration

`mesh.config.json` lives next to the site (all fields optional except `site`):

```json
{
  "site": "./site",
  "build": "npm run build",
  "output": "dist",
  "cluster": "http://127.0.0.1:9094",
  "key": "docs-key",
  "naming": { "type": "hns", "domain": "docs.example" }
}
```

`naming.type` is `hns` (Handshake via shoX) or `ens` (ethers.js). Without it the
CLI stops after IPNS and prints the gateway URLs.

`gateway` sets the host used in those printed links. When it is unset the CLI
uses `http://127.0.0.1` plus `MESH_HTTP_PORT`, so a node on `:8081` prints
`:8081` links without extra flags.

The node stack reads `.env` (written by `install.sh`, never committed):

| Variable | Default | Purpose |
| --- | --- | --- |
| `MESH_HTTP_PORT` | `80` | public gateway port; also the CLI's default link port |
| `MESH_DOMAIN` | empty | domain for automatic HTTPS |
| `MESH_STORAGE_MAX` | `50GB` | kubo repo soft ceiling |
| `MESH_GC_INTERVAL` | `21600` | seconds between GC runs |
| `CLUSTER_SECRET` | generated | shared cluster membership secret |
| `CLUSTER_USER` / `CLUSTER_PASSWORD` | generated | cluster REST basic auth |

The CLI also reads `OURO_CLUSTER_API`, `OURO_IPFS_API` and `OURO_GATEWAY`, and
falls back to the legacy `MESH_CLUSTER_API`, `MESH_IPFS_API` and `MESH_GATEWAY`.

## Disk usage

The node pins what it is asked to pin, so the repo grows. A small `gc` service
sets kubo's `Datastore.StorageMax` and runs `repo gc` on a timer:

```
MESH_STORAGE_MAX=50GB     # soft ceiling reported by kubo
MESH_GC_INTERVAL=21600    # seconds between GC runs (6 h)
```

Both live in `.env` and are written by `install.sh`. `repo gc` removes only
unpinned blocks — content pinned through the cluster stays. To collect
immediately:

```sh
docker compose exec ipfs ipfs repo gc
docker compose exec ipfs ipfs repo stat
```

## Layout

```
docker-compose.yml   node stack (kubo, ipfs-cluster, caddy, yggdrasil)
install.sh           one-line installer for a node
caddy/Caddyfile      gateway: /healthz and /ipfs/*
yggdrasil/           mesh config (generated on first start)
cli/                 ouro CLI (TypeScript; also installs as `mesh-deploy`)
scripts/join.sh      cluster membership helper (REST, no binaries)
scripts/ledger.py    contribution ledger snapshots
```

## Contribution ledger

`scripts/ledger.py` records how many pins each peer actually holds, so a mesh
can keep a rough record of who is carrying what:

```sh
./scripts/ledger.py snapshot   # append a snapshot to ledger/ledger.jsonl
./scripts/ledger.py report     # first vs latest snapshot per peer
./scripts/ledger.py match --targets ledger/targets.json   # pinned share vs agreed share
```

It is bookkeeping, not a currency: no payments, no tokens, no scoring rules.
Extend it if your mesh agrees on a barter policy.

## Monitoring

```sh
./scripts/status.sh   # containers, gateway, cluster id, peers, pins, storage, repo size
```

It reads `.env` for the cluster URL and credentials, prints one line per check and
exits non-zero if anything is down, so it works in cron or a systemd timer.

## Release

```sh
./scripts/release.sh 0.2.0     # bump cli version, build, commit, tag v0.2.0
git push --follow-tags
```

CI (`.github/workflows/ci.yml`) runs the same gates as `./scripts/verify.sh`:
shellcheck, compose config, hadolint, CLI typecheck/lint/tests, gitleaks, semgrep
and `npm audit`. Publishing the CLI to npm is just `npm publish` from `cli/`.

## Operator manual

Every check CI runs is available locally:

```sh
./scripts/install-hooks.sh   # once: gitleaks pre-push hook via core.hooksPath
./scripts/verify.sh          # all gates: shell, python, compose, hadolint,
                             # cli typecheck/lint/test, gitleaks, semgrep, audit
```

Day-to-day:

| Symptom | Check | Fix |
| --- | --- | --- |
| Gateway returns 5xx | `./scripts/status.sh` | `docker compose up -d ipfs cluster caddy` |
| Peers stuck at 1 | `./scripts/join.sh peers` | re-run `join.sh add <multiaddr>` |
| Deploy fails at add | `./scripts/status.sh` (pins) | check cluster REST creds in `.env` |
| Disk filling | `docker compose logs gc` | lower `MESH_STORAGE_MAX` |
| CI red on a PR | `./scripts/verify.sh` | fix locally before pushing |

Rules the code must keep: [INVARIANTS.md](INVARIANTS.md) (I1–I20). Never weaken one
silently — change the invariant, its rationale and the code in the same commit.

## Windows

The node half is a Docker Compose stack, so run it inside **WSL2** with Docker
Desktop's WSL integration enabled, or in Git Bash with Docker Desktop:

```powershell
wsl --install -d Ubuntu
wsl -d Ubuntu -- bash -lc "curl -fsSL https://raw.githubusercontent.com/user4563889757/mesh-deploy/master/install.sh | sh"
```

`install.ps1` runs on Docker Desktop without WSL: it writes `.env`, starts the
core stack, enables cluster REST auth and waits for the gateway. It does not
start Yggdrasil, because Docker Desktop has no `/dev/net/tun`.

The CLI runs natively on Windows (Node 20+), and does not need Docker:

```powershell
cd cli; npm install; npm run build
node dist/index.js ..\site --cluster http://127.0.0.1:9094
```

## Raspberry Pi and arm64

Every image in the stack publishes arm64 builds (kubo, ipfs-cluster, caddy,
yggdrasil), so a Pi 4/5 running 64-bit Raspberry Pi OS works with no changes:

```sh
curl -fsSL https://raw.githubusercontent.com/user4563889757/mesh-deploy/master/install.sh | sh -s -- --port 8081
```

Use `8081`, not `8080`: kubo's raw gateway already binds `127.0.0.1:8080`.

A Pi on a home connection is usually behind CGNAT: peers can still reach you
over Yggdrasil, but public HTTP needs a forwarded port or a tunnel. Set
`MESH_STORAGE_MAX=8GB` in `.env` before starting so the repo does not fill the
SD card, and prefer an SSD over microSD for the `data/` directory.

## Publish your fork

The installer clones from `REPO_URL`, which defaults to the upstream repo. Point
a fork at itself so volunteers pull your copy:

```sh
MESH_REPO_URL=https://github.com/<you>/mesh-deploy.git ./install.sh
```

For a fork under a different name, also edit `REPO_URL` in `install.sh` (or keep
exporting `MESH_REPO_URL`). The CLI reads `OURO_CLUSTER_API` / `OURO_IPFS_API`
first, then the legacy `MESH_*` names, so old scripts keep working.

## Notes

Content is public by design — anyone with the CID can fetch it. Do not publish
secrets, and keep `CLUSTER_SECRET` and `yggdrasil.conf` out of git.

## License

MIT — see [LICENSE](LICENSE).
