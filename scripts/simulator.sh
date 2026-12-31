#!/bin/bash
# Copyright (c) 2026 Modaal.dev
# SPDX-License-Identifier: GPL-3.0-only
#
# simulator.sh iphone|ipad|se
# Boots the first iPhone or iPad simulator of the newest iOS, and prints its udid. `se` is an iPhone SE, whose Home button lets an app stand
# upside down. Xcode 27 makes no simulator of it by itself, so this script does when there is none.
set -euo pipefail
kind=${1:?"usage: scripts/simulator.sh iphone|ipad|se"}
udid=$(xcrun simctl list devices available --json | /usr/bin/python3 -c '
import json, re, sys
kind = {"iphone": "iPhone", "ipad": "iPad", "se": "iPhone SE"}[sys.argv[1]]
found = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    version = re.search(r"\.iOS-(\d+)-(\d+)$", runtime)
    if version:
        found += [([int(part) for part in version.groups()], device["udid"]) for device in devices if device["name"].startswith(kind)]
newest = max((version for version, _ in found), default=None)
print(next((udid for version, udid in found if version == newest), ""))
' "$kind")
if [[ -z $udid && $kind == se ]]; then udid=$(xcrun simctl create "iPhone SE" "iPhone SE (3rd generation)"); fi
xcrun simctl bootstatus "$udid" -b >&2
echo "$udid"
