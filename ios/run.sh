#!/bin/zsh
# Builds the app, runs it in the iOS Simulator and takes a screenshot.
#   ./run.sh shot.png [launch arguments, e.g. -day 20261213 -open game:401810234]
set -euo pipefail
cd "${0:A:h}"
DEVICE="${DEVICE:-iPhone 17}"
# A simulator is named, or given by its identifier when two share a name.
if [[ "$DEVICE" =~ ^[0-9A-F-]{36}$ ]]; then DESTINATION="platform=iOS Simulator,id=$DEVICE"; else DESTINATION="platform=iOS Simulator,name=$DEVICE"; fi
OUT="${1:-}"; shift || true
xcodegen >/dev/null
xcodebuild -project NBAScores.xcodeproj -scheme NBAScoresApp -destination "$DESTINATION" \
  -derivedDataPath DerivedData build 2>&1 | grep -E "error|warning: [^M]|BUILD" | sort -u || true
[[ -d DerivedData/Build/Products/Debug-iphonesimulator/NBAScoresApp.app ]] || exit 1
xcodebuild -project NBAScores.xcodeproj -scheme NBAScoresApp -destination "$DESTINATION" \
  -derivedDataPath DerivedData build 2>&1 | grep -q "BUILD SUCCEEDED" || exit 1
xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE" >/dev/null
xcrun simctl terminate "$DEVICE" com.onra.nba-scores.ios 2>/dev/null || true
xcrun simctl install "$DEVICE" DerivedData/Build/Products/Debug-iphonesimulator/NBAScoresApp.app
xcrun simctl launch "$DEVICE" com.onra.nba-scores.ios "$@" >/dev/null
if [[ -n "$OUT" ]]; then
  sleep "${WAIT:-6}"
  xcrun simctl io "$DEVICE" screenshot "$OUT" >/dev/null 2>&1
  sips -Z 1300 "$OUT" >/dev/null
  echo "Wrote $OUT"
fi
