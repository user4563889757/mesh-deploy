#!/usr/bin/env python3
"""Append a peer multiaddr to cluster.peer_addresses, deduplicated."""
import json
import sys

path, addr = sys.argv[1], sys.argv[2]
with open(path) as fh:
    data = json.load(fh)
peers = data.setdefault("cluster", {}).setdefault("peer_addresses", [])
if addr in peers:
    print(f"already present: {addr}")
else:
    peers.append(addr)
    with open(path, "w") as fh:
        json.dump(data, fh, indent=2)
        fh.write("\n")
print(f"peer_addresses: {len(peers)}")
