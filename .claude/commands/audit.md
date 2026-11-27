---
description: Run every quality gate and report the raw output
---

Run the full verification stack and report results verbatim. Do not fix
anything in this command.

1. `./scripts/verify.sh 2>&1 | tee /tmp/mesh-verify.log; echo "exit=$?"`
2. Read `INVARIANTS.md` and walk I1–I20. For each, state PASS, FAIL, or
   NOT VERIFIED with the evidence line from the log.
3. Report:
   - the raw output of the failing step(s), untrimmed;
   - every invariant that no tool covers, and what manual check it needs;
   - anything the tooling cannot see (runtime behaviour, real DNS/ENS).

Never report a gate as passing without the command output that shows it.
