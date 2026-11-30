#!/usr/bin/env python3
"""Contribution ledger: how many pins each cluster peer actually holds.

This is a bookkeeping aid, not a currency. It reads the cluster REST API and
appends one snapshot per run to ledger/ledger.jsonl so operators can see who is
carrying the mesh over time.

usage: ledger.py [snapshot|report|match] [--api URL] [--file PATH] [--targets PATH]
"""
import argparse
import base64
import json
import os
import sys
import time
import urllib.request

DEFAULT_API = "http://127.0.0.1:9094"
DEFAULT_FILE = os.path.join("ledger", "ledger.jsonl")


def parse_env_file(text):
    """KEY=VALUE lines, ignoring comments, blanks and anything malformed."""
    values = {}
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip().strip('"').strip("'")
    return values


def load_env(path=".env"):
    """Fill the process environment from .env without overriding what is set."""
    try:
        with open(path, encoding="utf-8") as fh:
            values = parse_env_file(fh.read())
    except FileNotFoundError:
        return
    for key, value in values.items():
        os.environ.setdefault(key, value)


def cluster_api():
    return os.environ.get("OURO_CLUSTER_API") or os.environ.get("MESH_CLUSTER_API") or DEFAULT_API


def auth_header():
    """Basic auth for the cluster REST API, matching scripts/cluster-auth.sh."""
    user = os.environ.get("CLUSTER_USER", "")
    password = os.environ.get("CLUSTER_PASSWORD", "")
    if not user or not password:
        return {}
    token = base64.b64encode(f"{user}:{password}".encode()).decode("ascii")
    return {"Authorization": f"Basic {token}"}


def open_url(url):
    request = urllib.request.Request(url, headers=auth_header())
    return urllib.request.urlopen(request, timeout=10)


def get_json(url):
    with open_url(url) as res:
        return json.loads(res.read().decode())


def fetch_pins(api):
    """The /pins endpoint streams newline-delimited JSON, not an array."""
    pins, offset = [], 0
    while True:
        with open_url(f"{api}/pins?limit=100&offset={offset}") as res:
            body = res.read().decode()
        page = [json.loads(line) for line in body.splitlines() if line.strip().startswith("{")]
        if not page:
            break
        pins.extend(page)
        if len(page) < 100:
            break
        offset += 100
    return pins


def tally(pins):
    peers = {}
    for pin in pins:
        for pid, entry in (pin.get("peer_map") or {}).items():
            row = peers.setdefault(pid, {"name": entry.get("peername") or "", "pinned": 0, "error": 0})
            status = (entry.get("status") or "").lower()
            if status == "pinned":
                row["pinned"] += 1
            elif status in {"pin_error", "unpin_error", "error"}:
                row["error"] += 1
    return peers


def snapshot(api, path):
    pins = fetch_pins(api)
    record = {"ts": int(time.time()), "pins": len(pins), "peers": tally(pins)}
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(record, sort_keys=True) + "\n")
    print(f"ledger: {len(pins)} pin(s), {len(record['peers'])} peer(s) -> {path}")
    return record


def report(path):
    try:
        with open(path, encoding="utf-8") as fh:
            lines = [json.loads(line) for line in fh if line.strip()]
    except FileNotFoundError:
        print(f"ledger: no snapshots at {path} yet", file=sys.stderr)
        return 1
    if not lines:
        print(f"ledger: {path} is empty", file=sys.stderr)
        return 1
    first, last = lines[0], lines[-1]
    print(f"snapshots {len(lines)}   pins {first['pins']} -> {last['pins']}")
    print(f"{'peer':<56} {'pinned':>7} {'errors':>7} {'delta':>6}")
    for pid, row in sorted(last["peers"].items(), key=lambda kv: -kv[1]["pinned"]):
        before = (first["peers"].get(pid) or {}).get("pinned", 0)
        print(f"{pid:<56} {row['pinned']:>7} {row['error']:>7} {row['pinned'] - before:>6}")
    return 0


def load_targets(path):
    try:
        with open(path, encoding="utf-8") as fh:
            raw = json.load(fh)
    except FileNotFoundError:
        print(f"ledger: no target weights at {path}", file=sys.stderr)
        return None
    except ValueError as exc:
        print(f"ledger: {path} is not valid JSON ({exc})", file=sys.stderr)
        return None
    peers = raw.get("peers") if isinstance(raw, dict) and "peers" in raw else raw
    return peers if isinstance(peers, dict) else None


def match(peers, targets, total_pins):
    """Compare each peer's share of the pins with the share it signed up for."""
    weights = {}
    for pid, row in peers.items():
        weight = targets.get(pid, targets.get(row.get("name") or ""))
        weights[pid] = None if weight is None else float(weight)
    known = {k: v for k, v in weights.items() if v is not None}
    if not known:
        print("ledger: no target weights matched a peer id or name", file=sys.stderr)
        return 1
    scale = sum(known.values()) or 1.0
    print(f"{'peer':<44} {'pinned':>7} {'share':>7} {'target':>7} {'delta':>7}")
    for pid, row in sorted(peers.items(), key=lambda kv: -kv[1]["pinned"]):
        share = (row["pinned"] / total_pins * 100) if total_pins else 0.0
        weight = weights[pid]
        if weight is None:
            print(f"{pid:<44} {row['pinned']:>7} {share:>6.1f}% {'-':>7} {'-':>7}")
            continue
        want = weight / scale * 100
        print(f"{pid:<44} {row['pinned']:>7} {share:>6.1f}% {want:>6.1f}% {share - want:>+6.1f}")
    return 0


def run_match(api, path, targets_path):
    targets = load_targets(targets_path)
    if targets is None:
        return 1
    try:
        pins = fetch_pins(api)
    except Exception as exc:
        record = last_snapshot(path)
        if record is None:
            print(f"ledger: cluster unreachable ({exc}) and no snapshots", file=sys.stderr)
            return 1
        print(f"ledger: cluster unreachable ({exc}); using {path}", file=sys.stderr)
        return match(record["peers"], targets, record["pins"])
    return match(tally(pins), targets, len(pins))


def last_snapshot(path):
    try:
        with open(path, encoding="utf-8") as fh:
            lines = [json.loads(line) for line in fh if line.strip()]
    except FileNotFoundError:
        return None
    return lines[-1] if lines else None


def main(argv):
    load_env()
    parser = argparse.ArgumentParser(description="cluster contribution ledger")
    parser.add_argument("command", nargs="?", default="snapshot", choices=["snapshot", "report", "match"])
    parser.add_argument("--api", default=None, help=f"cluster REST API (default: {DEFAULT_API})")
    parser.add_argument("--file", default=DEFAULT_FILE)
    parser.add_argument("--targets", default=os.path.join("ledger", "targets.json"))
    args = parser.parse_args(argv)
    api = (args.api or cluster_api()).rstrip("/")
    if args.command == "snapshot":
        snapshot(api, args.file)
        return 0
    if args.command == "match":
        return run_match(api, args.file, args.targets)
    return report(args.file)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
