#!/bin/bash
# Usage: scripts/ci-screenshots.sh <output folder>
# Builds the iOS Example, launches it on a simulator of its own and saves the Home and Log tabs in light and dark mode:
# Home-light.png, Home-dark.png, Log-light.png, Log-dark.png (docs/PR-Screenshots.md). The simulator is deleted at the end; no other simulator is touched.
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

# The newest runtime that has a plain or Pro iPhone, and on it the highest model. Other models are left out on purpose: the
# iPhone Duo has two screens, and `simctl io screenshot` then fails with "Cannot choose between 2 displays".
picked=$(xcrun simctl list devices available -j |
  jq -r '[.devices | to_entries[] | select(.key | test("SimRuntime\\.iOS-")) | .key as $runtime | .value[]
    | (.deviceTypeIdentifier | capture("\\.iPhone-(?<model>[0-9]+)(?<pro>-Pro)?$")) as $m
    | {type: .deviceTypeIdentifier, runtime: $runtime,
       order: [($runtime | split("iOS-")[1] | split("-") | map(tonumber)), ($m.model | tonumber), ($m.pro // "")]}]
    | sort_by(.order) | last // empty | "\(.type) \(.runtime)"')
[[ -n "$picked" ]] || { echo "error: no iPhone <number> or iPhone <number> Pro simulator found" >&2; exit 1; }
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
tab=0
for screen in Home Log; do
  # `-cylDemoTab` is read by the Example's scene delegate.
  launched=$(xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE_ID" -cylDemoTab "$tab")
  PID=${launched##* }
  for appearance in light dark; do
    xcrun simctl ui "$UDID" appearance "$appearance"
    sleep 8
    # A crashed app would leave the simulator's home screen in the picture.
    kill -0 "$PID" 2> /dev/null || { echo "error: the Example stopped running before the $screen $appearance screenshot" >&2; exit 1; }
    shot="$OUT/$screen-$appearance.png"
    xcrun simctl io "$UDID" screenshot "$shot"
    [[ -s "$shot" ]] || { echo "error: $screen-$appearance.png is empty" >&2; exit 1; }
  done
  tab=$((tab + 1))
done
xcrun simctl terminate "$UDID" "$BUNDLE_ID"
