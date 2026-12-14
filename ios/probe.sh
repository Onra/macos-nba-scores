#!/bin/zsh
# Runs the app on a simulator with its probe on, and prints what the app says of its window:
#   DEVICE=<name or identifier> ./probe.sh [seconds]
set -euo pipefail
cd "${0:A:h}"
DEVICE="${DEVICE:-iPhone 17}"
if [[ "$DEVICE" =~ ^[0-9A-F-]{36}$ ]]; then DESTINATION="platform=iOS Simulator,id=$DEVICE"; else DESTINATION="platform=iOS Simulator,name=$DEVICE"; fi
xcodegen >/dev/null
xcodebuild -project NBAScores.xcodeproj -scheme NBAScoresApp -destination "$DESTINATION" -derivedDataPath DerivedData build 2>&1 | grep -E "error|BUILD" | sort -u
xcrun simctl terminate "$DEVICE" com.onra.nba-scores.ios 2>/dev/null || true
xcrun simctl install "$DEVICE" DerivedData/Build/Products/Debug-iphonesimulator/NBAScoresApp.app
FILE="$(xcrun simctl get_app_container "$DEVICE" com.onra.nba-scores.ios data)/tmp/probe.txt"
rm -f "$FILE"
xcrun simctl launch "$DEVICE" com.onra.nba-scores.ios -probe YES "${@:2}" >/dev/null
sleep "${1:-6}"
cat "$FILE"
