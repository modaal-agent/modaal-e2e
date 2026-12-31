#!/bin/bash
# Copyright (c) 2026 Modaal.dev
# SPDX-License-Identifier: MIT
#
# Folds and turns an iPhone Duo's simulator with AXe, https://github.com/cameroncooke/AXe (tried with 2.4.1):
#
#   brew install cameroncooke/axe/axe
#   e2e run --app <App.app> --udid <simulator> --control axe.sh
set -euo pipefail
udid=$1 verb=$2 value=$3

if [ "$verb" = fold ]; then exec axe hinge set "$value" --udid "$udid"; fi

# What AXe says of the screen that is lit: its `role`, `outer` or `inner`, and its `rotation`, how far its picture is turned.
screen() {
  local said
  said=$(axe --output json displays --udid "$udid") || { echo "$said" >&2; return 1; }
  plutil -extract "data.result.activeScreen.$1" raw -o - - <<< "$said"
}

role=$(screen role)
case "$role $value" in
  "outer portrait" | "inner landscapeLeft") wanted=0 ;;
  "outer landscapeRight" | "inner portrait") wanted=90 ;;
  "inner landscapeRight") wanted=180 ;;
  "outer landscapeLeft" | "inner portraitUpsideDown") wanted=270 ;;
  *) echo "AXe cannot do this: $verb $value"; exit 1 ;;
esac

# AXe turns the device by a quarter, and waits until the screen has turned too. The closed device's Home Screen never does.
for _ in 1 2 3; do
  now=$(screen rotation)
  case $(((wanted - now + 360) % 360)) in
    0) exit ;;
    270) turn=left ;;
    *) turn=right ;;
  esac
  axe rotate "$turn" --udid "$udid" --timeout 3 || exit 0
done
