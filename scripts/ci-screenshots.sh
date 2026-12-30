#!/bin/bash
# Usage: scripts/ci-screenshots.sh <output folder>
# Builds the iOS Example, launches it on a simulator of its own and saves Home-light.png and Home-dark.png
# (docs/PR-Screenshots.md). The simulator is deleted at the end; no other simulator is touched.
# Needs macOS with Xcode and jq. CYL_DERIVED_DATA: build folder, default cyl-dd-screenshots in the temporary folder. Keep it
# outside the checkout: the local package link .example-packages/ points to the repository root.
set -euo pipefail
mkdir -p "${1:?usage: $0 <output folder>}"
OUT=$(cd "$1" && pwd)
cd "$(dirname "$0")/.."
PROJECT=.examples/CYLDeallocBlockExecutor-Example.xcodeproj
SCHEME=CYLDeallocBlockExecutor-Example
DERIVED=${CYL_DERIVED_DATA:-${RUNNER_TEMP:-${TMPDIR:-/tmp}}/cyl-dd-screenshots}
# SwiftPM runs git itself; HTTP/1.1 first (docs/instructions/git.md).
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.version GIT_CONFIG_VALUE_0=HTTP/1.1

# The newest available iPhone gives the device type and runtime of the simulator created here.
picked=$(xcrun simctl list devices available -j |
  jq -r '[.devices | to_entries[] | select(.key | test("iOS")) | .key as $runtime | .value[] | select(.name | startswith("iPhone")) | "\(.deviceTypeIdentifier) \($runtime)"] | last // empty')
[[ -n "$picked" ]] || { echo "error: no iPhone simulator found" >&2; exit 1; }
read -r DEVICE_TYPE RUNTIME <<< "$picked"
UDID=$(xcrun simctl create cyl-cdbe-screenshots "$DEVICE_TYPE" "$RUNTIME")
trap 'xcrun simctl shutdown "$UDID" > /dev/null 2>&1 || true; xcrun simctl delete "$UDID" > /dev/null 2>&1 || true' EXIT
echo "simulator: $DEVICE_TYPE, $RUNTIME"
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b > /dev/null

# Package fetches are flaky: up to 4 attempts.
for attempt in 1 2 3 4; do
  if xcodebuild -resolvePackageDependencies -project "$PROJECT" -scheme "$SCHEME" -derivedDataPath "$DERIVED"; then break; fi
  [[ $attempt -lt 4 ]] || exit 1
  sleep $((attempt * 15))
done
xcodebuild build -project "$PROJECT" -scheme "$SCHEME" -configuration Debug -destination "id=$UDID" -derivedDataPath "$DERIVED" CODE_SIGNING_ALLOWED=NO

APP="$DERIVED/Build/Products/Debug-iphonesimulator/CYLDeallocBlockExecutor.app"
BUNDLE_ID=$(plutil -extract CFBundleIdentifier raw "$APP/Info.plist")
xcrun simctl install "$UDID" "$APP"
xcrun simctl ui "$UDID" appearance light
launched=$(xcrun simctl launch "$UDID" "$BUNDLE_ID")
PID=${launched##* }

shot() { # appearance
  xcrun simctl ui "$UDID" appearance "$1"
  sleep 8
  # A crashed app would leave the simulator's home screen in the picture.
  kill -0 "$PID" 2> /dev/null || { echo "error: the Example stopped running before the $1 screenshot" >&2; exit 1; }
  xcrun simctl io "$UDID" screenshot "$OUT/Home-$1.png"
  [[ -s "$OUT/Home-$1.png" ]] || { echo "error: Home-$1.png is empty" >&2; exit 1; }
}
shot light
shot dark
xcrun simctl terminate "$UDID" "$BUNDLE_ID"
