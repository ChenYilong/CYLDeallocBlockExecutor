#!/bin/bash
# Builds three small packages that depend on this package by path, in Swift (language mode 5), in Objective-C
# (`@import`) and in Swift 6 (language mode 6, strict concurrency), for the iOS Simulator. It checks that the package works as a Swift Package Manager dependency of other packages,
# such as the sub-components of CYLTabBarController. Run it from any folder: ./Tests/check-spm-consumers.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DD="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/dd-spm-consumers"
for consumer in Swift ObjC Swift6; do
  echo "== $consumer consumer"
  # A copy of the consumer next to a copy of the package, so that no .build or Xcode folder lands in the repository.
  WORK="$(mktemp -d)"
  mkdir -p "$WORK/Tests"
  cp -R "$ROOT/Package.swift" "$ROOT/CYLDeallocBlockExecutor" "$WORK/"
  cp -R "$ROOT/Tests/SPMConsumers" "$WORK/Tests/"
  (cd "$WORK/Tests/SPMConsumers/$consumer" &&
    xcodebuild build -scheme "${consumer}Consumer" -destination 'generic/platform=iOS Simulator' \
      -derivedDataPath "$DD-$consumer" SWIFT_TREAT_WARNINGS_AS_ERRORS=NO)
  rm -rf "$WORK"
done
echo "SPM consumers: OK"
