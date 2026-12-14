#!/bin/zsh
# Walks through the app in the iOS Simulator and takes screenshots (see UITests/Walkthrough.swift).
#   ./ui.sh out-folder "steps" [launch arguments]
#   ./ui.sh /tmp/shots "shot:today;swipeLeft;shot:tomorrow;tap:Standings;shot:standings" -day 20261212
set -euo pipefail
cd "${0:A:h}"
DEVICE="${DEVICE:-iPhone 17}"
# A simulator is named, or given by its identifier when two share a name.
if [[ "$DEVICE" =~ ^[0-9A-F-]{36}$ ]]; then DESTINATION="platform=iOS Simulator,id=$DEVICE"; else DESTINATION="platform=iOS Simulator,name=$DEVICE"; fi
OUT="$1"; STEPS="$2"; shift 2
mkdir -p "$OUT"
xcodegen >/dev/null
TEST_RUNNER_UI_OUT="$OUT" TEST_RUNNER_UI_STEPS="$STEPS" TEST_RUNNER_UI_ARGS="$*" \
  xcodebuild -project NBAScores.xcodeproj -scheme NBAScoresApp -destination "$DESTINATION" \
  -derivedDataPath DerivedData test 2>&1 | grep -E "error:|TEST|BUILD FAILED|failed" | sort -u || true
for f in "$OUT"/*.png; do sips -Z 1300 "$f" >/dev/null; done
ls "$OUT"
