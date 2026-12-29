#!/bin/bash
# Copyright (c) 2026 Modaal.dev
# SPDX-License-Identifier: GPL-3.0-only
#
# archive.sh
# Builds e2e for Apple silicon and writes .build/archive/e2e-macos-arm64.zip, which holds the command and its license, and the
# archive's checksum beside it. The file in the archive then has to say its version and to read the sample's tests.
set -euo pipefail
cd "$(dirname "$0")/.."
folder=.build/archive name=e2e-macos-arm64.zip

swift build -c release --arch arm64 --product e2e
rm -rf "$folder"
mkdir -p "$folder/tried"
zip -qj "$folder/$name" "$(swift build -c release --arch arm64 --show-bin-path)/e2e" LICENSE
(cd "$folder" && shasum -a 256 "$name" > "$name.sha256")

(cd "$folder" && shasum -a 256 -c "$name.sha256" && unzip -q "$name" -d tried)
grep -qx "let version = \"$("$folder/tried/e2e" --version)\"" Sources/e2e/main.swift
"$folder/tried/e2e" check --tests Sample/e2e > /dev/null
rm -rf "$folder/tried"
ls -l "$folder"
