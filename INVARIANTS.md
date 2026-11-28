# INVARIANTS

Rules the codebase must keep. Every change is checked against this list.
A change that breaks one is rejected, not adjusted around.

## Security

- [ ] **I1 — No shell string interpolation of untrusted data.** Process
  arguments are arrays. `sh -c` is allowed only for the user's own build
  command read from `mesh.config.json`, and that value never comes from
  CLI flags, HTTP responses, or file names.
- [ ] **I2 — No secrets in the repo or in logs.** `.env`, `data/cluster/`,
  and anything holding `CLUSTER_SECRET`, `CLUSTER_PASSWORD`,
  `ENS_PRIVATE_KEY`, or provider tokens stay out of git and out of output.
  Scripts print names, never values.
- [ ] **I3 — Loopback by default.** Kubo API (5001), cluster REST (9094),
  cluster swarm (9096) and the gateway upstream (8080) bind `127.0.0.1`.
  Only 4001, the gateway port, and 443/443-udp are public.
- [ ] **I4 — Every privileged call is authenticated.** Cluster REST is
  reachable only with basic auth once `cluster-auth.sh` has run; the CLI
  sends `Authorization: Basic` whenever credentials are configured.
- [ ] **I5 — No silent fallbacks that hide failure.** When the cluster REST
  add fails the CLI either falls back to kubo explicitly (logged) or exits
  non-zero. It never reports success for a pin that did not happen.
- [ ] **I6 — Child processes never inherit the whole environment.** Only
  the variables a command needs are passed through.

## Behaviour

- [ ] **I7 — Idempotent operations.** `install.sh`, `join.sh`,
  `cluster-auth.sh`, and `mesh-deploy` can be re-run without duplicating
  services, peers, or pins.
- [ ] **I8 — Dry run means no writes.** `--dry-run` performs builds in a
  temp directory and never publishes, pins, or names anything.
- [ ] **I9 — Exit codes are meaningful.** `0` success, `1` operational
  failure, `2` usage error. Scripts use `set -euo pipefail`.
- [ ] **I10 — Output stays parseable.** Human lines go to stdout, warnings
  and errors to stderr, and `--json`-capable commands emit one JSON object.

## Quality gates

- [ ] **I11 — TypeScript strict, zero errors.** `tsc --noEmit` with
  `strict`, `noUncheckedIndexedAccess`, `noImplicitOverride`,
  `noFallthroughCasesInSwitch`, `exactOptionalPropertyTypes`.
- [ ] **I12 — Zero lint findings.** ESLint (typescript-eslint) with
  `--max-warnings 0`.
- [ ] **I13 — Zero shell findings.** `shellcheck` on every `*.sh` with no
  severity filter.
- [ ] **I14 — Compose files stay valid.** `docker compose config -q` passes
  for `docker-compose.yml` and `docker-compose.lite.yml`.
- [ ] **I15 — Images stay clean.** `hadolint` passes on every Dockerfile.
- [ ] **I16 — No known vulnerable dependencies.** `npm audit` reports zero
  vulnerabilities at `low` and above.
- [ ] **I17 — No secrets in history.** `gitleaks` runs pre-push and in CI.
- [ ] **I18 — Behaviour is proven.** `npm test` covers CID decoding and config
  precedence as units. `MESH_E2E=1 npm test` runs the real deploy path against a
  live kubo/cluster pair (skipped by default so the suite stays offline). CI runs
  the unit suite as a required job; the e2e case runs wherever a cluster exists.
  *Changed 2026-11-28 from "testcontainers required in CI" because no testcontainers
  dependency exists and CI has no provisioned cluster — the gated e2e is the honest
  equivalent until one is added.*
- [ ] **I19 — Conventional commits.** `type(scope): subject`, imperative,
  lower-case, no trailing period.
- [ ] **I20 — Small diffs.** One concern per commit; generated files
  (`data/`, `build/`, `node_modules/`) never committed.

## How to check

Run `./scripts/verify.sh`. It executes I11–I18 in order and stops at the
first failure. `/audit` runs it and reports the raw output.
