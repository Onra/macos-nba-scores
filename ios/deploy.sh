#!/bin/zsh
# Builds the app and puts it on the iPhone that is plugged in (or on the same Wi-Fi), then opens it.
# The team that signs it is in Local.xcconfig (see Signing.xcconfig). With a free Apple ID the app
# stops opening after 7 days: run this again.
#   ./deploy.sh              the first iPhone within reach
#   ./deploy.sh "iPhone Duo" the one whose name holds these words
set -euo pipefail
cd "${0:A:h}"
# An iPhone this Mac knows but cannot reach is listed as "unavailable".
DEVICE=$(xcrun devicectl list devices 2>/dev/null | awk -v want="${1:-}" '/physical/ && !/unavailable/ && index($0, want) { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9A-F]{8}-[0-9A-F]{16}$/) { print $i; exit } }')
[[ -n "$DEVICE" ]] || { echo "No iPhone within reach: plug it in and unlock it."; exit 1 }
xcodegen >/dev/null
xcodebuild -project NBAScores.xcodeproj -scheme NBAScoresApp -configuration Debug -destination "id=$DEVICE" \
  -derivedDataPath DerivedData -allowProvisioningUpdates -allowProvisioningDeviceRegistration build 2>&1 \
  | grep -E "error|BUILD" | sort -u
xcrun devicectl device install app --device "$DEVICE" DerivedData/Build/Products/Debug-iphoneos/NBAScoresApp.app >/dev/null
xcrun devicectl device process launch --device "$DEVICE" com.onra.nba-scores.ios | tail -1
