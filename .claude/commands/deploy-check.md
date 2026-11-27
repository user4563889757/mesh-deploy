---
description: Pre-deploy check — node is healthy and a site is actually served
argument-hint: [site directory, default: ./site]
---

Verify the deployment path end to end before claiming a site is live.

1. `./scripts/status.sh` — must print `status: ok` and exit 0. Paste it.
2. `curl -fsS http://127.0.0.1:${MESH_HTTP_PORT:-80}/healthz` — expect 200.
3. `cd cli && node dist/index.js "${1:-./site}" --dry-run` — the build must
   succeed and no pin/IPNS/name may be published.
4. Publish for real: `node dist/index.js "${1:-./site}"`. Record the CID.
5. `curl -fsS http://127.0.0.1:${MESH_HTTP_PORT:-80}/ipfs/<cid>/ | head -40`
   — must return the site's own markup, not a gateway error page.
6. If IPNS was published, repeat step 5 against `/ipns/<key>/`.
7. Check `scripts/ledger.py snapshot` recorded the pin.

Report each step with its command and output. If any step fails, stop and
say which invariant (I5, I7, I10) is at risk. Never report a site as live
without step 5's output.
