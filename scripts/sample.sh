#!/bin/bash
# Copyright (c) 2026 Modaal.dev
# SPDX-License-Identifier: GPL-3.0-only
#
# sample.sh <udid> [test or option of `e2e run` …]
# Builds e2e and the sample app, and runs the sample's tests on a booted simulator. Those in Sample/e2e have to pass. With nothing after
# the udid it goes on with those in Sample/failing, which have to fail as Sample/failing/expected.txt says.
set -euo pipefail
cd "$(dirname "$0")/.."
udid=${1:?"usage: scripts/sample.sh <udid of a booted simulator> [test, or option of e2e run …]"}
shift

swift build --product e2e
xcodebuild build -quiet -project Sample/Sample.xcodeproj -scheme Sample -destination "id=$udid" -derivedDataPath .build/sample
run() { .build/debug/e2e run --app .build/sample/Build/Products/Debug-iphonesimulator/Sample.app --udid "$udid" "$@"; }

run --tests Sample/e2e --out .build/e2e/sample "$@"
[[ $# == 0 ]] || exit 0

status=0
run --tests Sample/failing --out .build/e2e/failing || status=$?
[[ $status == 1 ]] || { echo "The failing tests ended with status $status, not 1."; exit 1; }
# Without the seconds, which differ from run to run.
/usr/bin/python3 -c '
import json, re, sys
for test in json.load(open(sys.argv[1]))["tests"]:
    files = [name for name in ("picture", "elements", "stack") if name in test]
    row = [test["id"], test["state"], re.sub(r"\d+(\.\d+)? s", "… s", test.get("error", "")), *files]
    print(" | ".join(filter(None, row)))
' .build/e2e/failing/result.json | diff Sample/failing/expected.txt -
echo "The failing tests failed as they should."
