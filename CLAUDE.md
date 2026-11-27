# CLAUDE.md

Working agreement for agents and humans in this repository. Read
`INVARIANTS.md` before changing anything; the invariants are the contract.

## What this is

`mesh-deploy` is an open-source host for static sites on IPFS. Two halves:

- **Node** — `docker-compose.yml` runs kubo (IPFS), ipfs-cluster, a Caddy
  gateway, an optional Yggdrasil mesh interface, and a GC sidecar.
  `install.sh` prepares a host and starts it.
- **CLI** — `cli/` (TypeScript) builds a site directory, adds it to the
  cluster over REST, prints the CID, publishes IPNS, and optionally sets a
  Handshake (`shox`) or ENS contenthash.

Licence: MIT. Everything shipped is runnable code — no pseudocode, no
placeholders that pretend to work.

## Build order

Work the phases in order. A phase is done when its verification passes and
the commit exists; do not start the next one early.

1. **Node stack** — compose services, `install.sh`, Caddy routing,
   health checks. Verify: `docker compose config -q`, `shellcheck`,
   `scripts/status.sh` reports `ok`.
2. **Publish path** — CLI add to cluster (REST, kubo fallback), CID
   printing, gateway URL. Verify: a real site is pinned and fetchable
   through `/ipfs/<cid>`.
3. **IPNS** — key handling, publish, `/ipns/<key>` resolution.
4. **Cluster membership** — `scripts/join.sh`, peer addresses, auth
   wiring. Verify: two nodes report two peers.
5. **Naming** — Handshake and ENS contenthash. Verify: live lookup when
   keys are supplied; otherwise documented as untested.
6. **Operations** — GC/quota, ledger, monitoring, packaging, docs site.
   Verify: `scripts/status.sh`, `scripts/ledger.py match`, CI green.

## Commands

```sh
./install.sh --dir ~/mesh            # prepare and start a node
./scripts/join.sh add <multiaddr>    # join an existing cluster
./scripts/cluster-auth.sh            # enable REST basic auth
./scripts/status.sh                  # one-screen health summary
./scripts/verify.sh                  # all quality gates (I11–I18)
cd cli && npm ci && npm run build    # compile the CLI
node cli/dist/index.js ./site --dry-run
```

## TypeScript

`cli/tsconfig.json` must keep `strict`, `noUncheckedIndexedAccess`,
`noImplicitOverride`, `noFallthroughCasesInSwitch`, and
`exactOptionalPropertyTypes`. No `any` without a comment saying why. No
`@ts-ignore`; use `@ts-expect-error` with a reason. Node APIs are imported
as `node:` specifiers.

## Style

- Shell: `#!/usr/bin/env bash`, `set -euo pipefail`, quote every expansion,
  `[[ ]]` for tests, functions over long inline blocks.
- TypeScript: named exports, explicit return types on exported functions,
  errors as `throw new Error("what failed: why")`.
- Docs: second person, present tense, no marketing adjectives.

## Commits

Conventional Commits, one concern per commit:

```
feat(cli): publish IPNS after a successful pin
fix(node): keep Caddy alive when MESH_DOMAIN is empty
chore(ci): run shellcheck on every shell script
```

Imperative, lower-case, no trailing period. Reference an invariant when the
change protects one (`fix(cli): reject shell metacharacters (I1)`).

## Rules

- Never weaken an invariant silently. If a rule has to change, change
  `INVARIANTS.md` in the same commit and say why in the body.
- Never commit `data/`, `node_modules/`, `build/`, or any `.env*` file.
- Never print secret values. Print the variable name and whether it is set.
- Prefer reversible changes; back up before editing user configuration.
- Keep the diff small. If a task needs more than one concern, split it.
