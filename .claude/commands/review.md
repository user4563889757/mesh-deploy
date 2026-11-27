---
description: Review the current diff against the invariants
argument-hint: [path or git range, default: working tree]
---

Review `$1` (default: `git diff` plus untracked files) as a reviewer, not
an author.

1. Read `INVARIANTS.md`. For the diff, name every invariant it touches and
   whether it holds.
2. Look for: command injection (I1), secret leakage into output or git
   (I2), new public port bindings (I3), unauthenticated calls (I4),
   swallowed errors or fake success (I5), inherited env (I6), non-idempotent
   scripts (I7), writes during `--dry-run` (I8), wrong exit codes (I9).
3. Check behaviour claims against code: does the CID printed come from the
   response, or is it recomputed? Does a failed pin still exit 0?
4. Report findings as `path:line — problem — why it matters — fix`. Rank
   blocking first. Say "no findings" only after checking each item above.

Do not edit files. Do not re-run the whole suite; `./scripts/verify.sh` is
the audit command.
