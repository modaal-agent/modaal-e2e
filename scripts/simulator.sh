#!/bin/bash
# Copyright (c) 2026 Modaal.dev
# SPDX-License-Identifier: GPL-3.0-only
#
# simulator.sh iphone|ipad
# Boots the first iPhone or iPad simulator of the newest iOS, and prints its udid.
set -euo pipefail
udid=$(xcrun simctl list devices available --json | /usr/bin/python3 -c '
import json, re, sys
kind = {"iphone": "iPhone", "ipad": "iPad"}[sys.argv[1]]
found = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    version = re.search(r"\.iOS-(\d+)-(\d+)$", runtime)
    if version:
        found += [([int(part) for part in version.groups()], device["udid"]) for device in devices if device["name"].startswith(kind)]
newest = max(version for version, _ in found)
print(next(udid for version, udid in found if version == newest))
' "${1:?"usage: scripts/simulator.sh iphone|ipad"}")
xcrun simctl bootstatus "$udid" -b >&2
echo "$udid"
