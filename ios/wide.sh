#!/bin/zsh
# Runs the app in a window of any size on a simulator, as on the open iPhone Duo, and takes a screenshot.
#   DEVICE=<identifier> ./wide.sh 951x669 shot.png [launch arguments]
set -euo pipefail
cd "${0:A:h}"
DEVICE="${DEVICE:?the identifier of a simulator that has a resizable display}"
SIZE="$1"; OUT="$2"; shift 2
xcodegen >/dev/null
xcodebuild -project NBAScores.xcodeproj -scheme NBAScoresApp -destination "platform=iOS Simulator,id=$DEVICE" \
  -derivedDataPath DerivedData build 2>&1 | grep -E "error|BUILD" | sort -u
xcrun simctl terminate "$DEVICE" com.onra.nba-scores.ios 2>/dev/null || true
xcrun simctl install "$DEVICE" DerivedData/Build/Products/Debug-iphonesimulator/NBAScoresApp.app
FILE="$(xcrun simctl get_app_container "$DEVICE" com.onra.nba-scores.ios data)/tmp/probe.txt"
rm -f "$FILE"
xcrun simctl launch "$DEVICE" com.onra.nba-scores.ios -probe YES "$@" >/dev/null
sleep 4
# The session lasts as long as the command: it is ended once the screenshot is taken.
pkill -INT -f "appResize start" 2>/dev/null || true
(xcrun devicectl device appResize start --device "$DEVICE" --preferred-size "$SIZE" >/dev/null 2>&1 &)
sleep "${WAIT:-9}"
xcrun simctl io "$DEVICE" screenshot --display=5 "$OUT" >/dev/null 2>&1
pkill -INT -f "appResize start" 2>/dev/null || true
sips -Z 1500 "$OUT" >/dev/null
grep size "$FILE" | tail -1
