#!/usr/bin/env bash
# Prints the UDID of the newest available iPhone simulator; fails if there is none.
set -euo pipefail
xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
for runtime in sorted(devices, reverse=True):
    if "iOS" not in runtime:
        continue
    for d in devices[runtime]:
        if d["name"].startswith("iPhone") and d.get("isAvailable", True):
            print(d["udid"])
            sys.exit(0)
sys.exit("no available iPhone simulator")
'
