#!/bin/bash
# Copyright (c) 2026 Modaal.dev
# SPDX-License-Identifier: MIT
#
# Folds and turns an iPhone Duo's simulator with `hinge`, https://github.com/artemnovichkov/hinge (tried with 0.4.1):
#
#   brew install artemnovichkov/tap/hinge
#   e2e run --app <App.app> --udid <simulator> --control hinge.sh
set -euo pipefail
udid=$1 verb=$2 value=$3

case "$verb $value" in
  "fold "*) exec hinge --device "$udid" set "$value" ;;
  "rotate portrait") way=portrait ;;
  "rotate landscapeLeft") way=landscape-left ;;
  "rotate landscapeRight") way=landscape-right ;;
  "rotate portraitUpsideDown") way=portrait-upside-down ;;
  *) echo "hinge cannot do this: $verb $value"; exit 1 ;;
esac
exec hinge --device "$udid" orient "$way"
