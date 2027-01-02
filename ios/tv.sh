#!/bin/zsh
# Builds the Apple TV app, runs it in the tvOS Simulator and takes a screenshot.
#   ./tv.sh shot.png [launch arguments, the iPhone app's: -sport nfl -tab standings -open game:401810234]
set -euo pipefail
cd "${0:A:h}"
DEVICE="${DEVICE:-Apple TV 4K (4th generation) (at 1080p)}"
if [[ "$DEVICE" =~ ^[0-9A-F-]{36}$ ]]; then DESTINATION="platform=tvOS Simulator,id=$DEVICE"; else DESTINATION="platform=tvOS Simulator,name=$DEVICE"; fi
OUT="${1:-}"; shift || true
xcodegen >/dev/null
xcodebuild -project NBAScores.xcodeproj -scheme MoneyTimeTV -destination "$DESTINATION" \
  -derivedDataPath DerivedDataTV build 2>&1 | grep -E "error:|BUILD" | grep -v "CoreSimulator\|DVTPlugIn\|locator class" | sort -u || true
APP=DerivedDataTV/Build/Products/Debug-appletvsimulator/MoneyTimeTV.app
[[ -d "$APP" ]] || exit 1
xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE" >/dev/null
xcrun simctl terminate "$DEVICE" com.onra.nba-scores.ios 2>/dev/null || true
xcrun simctl install "$DEVICE" "$APP"
xcrun simctl launch "$DEVICE" com.onra.nba-scores.ios "$@" >/dev/null
if [[ -n "$OUT" ]]; then
  sleep "${WAIT:-7}"
  xcrun simctl io "$DEVICE" screenshot "$OUT" >/dev/null 2>&1
  sips -Z 1920 "$OUT" >/dev/null
  echo "Wrote $OUT"
fi
