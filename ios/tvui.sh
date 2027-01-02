#!/bin/zsh
# Presses the remote through the Apple TV app in the tvOS Simulator and takes screenshots (see TVUITests/Remote.swift).
#   ./tvui.sh out-folder "steps" [launch arguments]
#   ./tvui.sh /tmp/shots "shot:scores;down:3;select;shot:game;right;down:5;shot:box" -sport nba
set -euo pipefail
cd "${0:A:h}"
DEVICE="${DEVICE:-Apple TV 4K (4th generation) (at 1080p)}"
if [[ "$DEVICE" =~ ^[0-9A-F-]{36}$ ]]; then DESTINATION="platform=tvOS Simulator,id=$DEVICE"; else DESTINATION="platform=tvOS Simulator,name=$DEVICE"; fi
OUT="$1"; STEPS="$2"; shift 2
mkdir -p "$OUT"
xcodegen >/dev/null
TEST_RUNNER_UI_OUT="$OUT" TEST_RUNNER_UI_STEPS="$STEPS" TEST_RUNNER_UI_ARGS="$*" TEST_RUNNER_UI_WAIT="${WAIT:-6}" \
  xcodebuild -project NBAScores.xcodeproj -scheme MoneyTimeTV -destination "$DESTINATION" \
  -derivedDataPath DerivedDataTV test 2>&1 | grep -E "error:|TEST|BUILD FAILED|failed" | grep -v "CoreSimulator\|DVTPlugIn\|locator class" | sort -u || true
ls "$OUT"
