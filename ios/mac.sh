#!/bin/zsh
# Builds "Money Time.app" for the Mac's menu bar: the iPhone app's screens in a panel under an icon.
#   ./mac.sh                      build into ios/build/
#   ./mac.sh install              also copy to /Applications and open it again
#   ./mac.sh shot out.png [args]  draw the panel into a file without showing it, with the launch
#                                 arguments the iPhone app takes (-sport nfl -tab standings …) and
#                                 --wait 8 --width 500 --height 800 --dark
set -euo pipefail
cd "${0:A:h}"
CONFIG=Release
[[ "${1:-}" == shot ]] && CONFIG=Debug
xcodegen >/dev/null
xcodebuild -project NBAScores.xcodeproj -scheme MoneyTimeMac -configuration $CONFIG -destination 'platform=macOS' \
  -derivedDataPath DerivedDataMac build 2>&1 | grep -E "error:|BUILD" | grep -v "CoreSimulator\|DVTPlugIn\|locator class" | sort -u
BUILT="DerivedDataMac/Build/Products/$CONFIG/Money Time.app"
[[ -d "$BUILT" ]] || exit 1

if [[ "${1:-}" == shot ]]; then
  OUT="${2:?a file to write}"; shift 2
  "$BUILT/Contents/MacOS/Money Time" --snapshot "$OUT" "$@"
  exit 0
fi

APP="build/Money Time.app"
rm -rf "$APP"
mkdir -p build
cp -R "$BUILT" "$APP"
echo "Built ios/$APP"

if [[ "${1:-}" == install ]]; then
  pkill -x "Money Time" || true
  rm -rf "/Applications/Money Time.app"
  cp -R "$APP" /Applications/
  open "/Applications/Money Time.app"
  echo "Installed and opened /Applications/Money Time.app"
fi
