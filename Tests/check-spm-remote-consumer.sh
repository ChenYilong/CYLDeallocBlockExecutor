#!/bin/bash
# A cold consumer of this repository by URL and revision, as a project that adds the package does. It writes a small
# package, resolves it with a new clone folder and the package cache switched off, builds it for the iOS Simulator,
# prints how much of this package SwiftPM downloaded (`repositories/`) and checked out (`checkouts/`), and runs the
# consumer's tests when a simulator is given.
#   ./Tests/check-spm-remote-consumer.sh <revision> [simulator UDID]
# The revision must be pushed (a full 40-character SHA). CYL_REPO_URL replaces the URL (default: this repository on GitHub);
# CYL_MAX_REPOSITORY_MB makes the script fail when the downloaded repository is larger.
set -euo pipefail
REVISION="${1:?usage: check-spm-remote-consumer.sh <full revision SHA> [simulator UDID]}"
UDID="${2:-}"
URL="${CYL_REPO_URL:-https://github.com/ChenYilong/CYLDeallocBlockExecutor.git}"
# GitHub over HTTP/1.1 (the `git` tag of AGENTS.md): SwiftPM runs git itself. Added to any GIT_CONFIG_* already set.
n="${GIT_CONFIG_COUNT:-0}"
export "GIT_CONFIG_KEY_$n=http.version" "GIT_CONFIG_VALUE_$n=HTTP/1.1" GIT_CONFIG_COUNT=$(( n + 1 ))
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/Sources/RemoteConsumer" "$WORK/Tests/RemoteConsumerTests"
cat > "$WORK/Package.swift" <<PKG
// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "RemoteConsumer",
    platforms: [.iOS(.v15)],
    products: [.library(name: "RemoteConsumer", targets: ["RemoteConsumer"])],
    dependencies: [.package(url: "$URL", revision: "$REVISION")],
    targets: [
        .target(name: "RemoteConsumer", dependencies: [.product(name: "CYLDeallocBlockExecutor", package: "CYLDeallocBlockExecutor")]),
        .testTarget(name: "RemoteConsumerTests", dependencies: ["RemoteConsumer"]),
    ]
)
PKG
cat > "$WORK/Sources/RemoteConsumer/RemoteConsumer.swift" <<'SRC'
import UIKit
import CYLDeallocBlockExecutor

public enum RemoteConsumer {
    public static func deallocBlockRuns() -> Bool {
        var ran = false
        autoreleasepool {
            let object = NSObject()
            object.cylWillDealloc(callback: { _, identifier, info in
                ran = identifier != cylDeallocCallbackIllegalIdentifier && info.isDealloc
            })
        }
        return ran
    }
    public static func lifecycleIdentifier(_ viewController: UIViewController) -> UInt {
        viewController.cylAddLifecycleCallback(for: .viewDidLoad) { _, _, _ in }
    }
}
SRC
cat > "$WORK/Tests/RemoteConsumerTests/RemoteConsumerTests.swift" <<'TST'
import XCTest
@testable import RemoteConsumer

final class RemoteConsumerTests: XCTestCase {
    func testDeallocBlockRuns() { XCTAssertTrue(RemoteConsumer.deallocBlockRuns()) }
    func testLifecycleCallbackGetsIdentifier() { XCTAssertNotEqual(RemoteConsumer.lifecycleIdentifier(UIViewController()), 0) }
}
TST
cd "$WORK"
# The cold fetch of this repository's full URL hung twice on 2026-12-09 (27 minutes, no output). It cannot use the
# -Swift mirror, because an unreleased commit exists only here. So each resolve gets CYL_RESOLVE_TIMEOUT seconds
# (default 600) and one retry with a new clone folder. Plain bash, because a CI runner may have no `timeout`.
resolve_cold() {
  rm -rf "$WORK/spm"
  xcodebuild -resolvePackageDependencies -clonedSourcePackagesDirPath "$WORK/spm" -disablePackageRepositoryCache &
  local pid=$!
  ( trap 'kill "$s" 2> /dev/null; exit 0' TERM; sleep "${CYL_RESOLVE_TIMEOUT:-600}" & s=$!; wait "$s"
    echo "resolve: no result after ${CYL_RESOLVE_TIMEOUT:-600} s, stopping it" >&2; kill -TERM "$pid" 2> /dev/null ) &
  local watchdog=$! rc=0
  wait "$pid" || rc=$?
  kill -TERM "$watchdog" 2> /dev/null || true
  wait "$watchdog" 2> /dev/null || true
  return "$rc"
}
START="$(date +%s)"
if ! resolve_cold; then
  echo "resolve: first attempt failed, retrying once" >&2
  START="$(date +%s)"
  resolve_cold
fi
echo "Resolved cold in $(( $(date +%s) - START )) s"
REPO_KB="$(du -sk "$WORK"/spm/repositories/CYLDeallocBlockExecutor-* | awk '{s+=$1} END {print s}')"
CHECKOUT_KB="$(du -sk "$WORK/spm/checkouts/CYLDeallocBlockExecutor" | awk '{print $1}')"
echo "repositories/ of this package: $((REPO_KB / 1024)) MB; checkouts/: $((CHECKOUT_KB / 1024)) MB"
xcodebuild build -scheme RemoteConsumer -destination 'generic/platform=iOS Simulator' \
  -clonedSourcePackagesDirPath "$WORK/spm" -derivedDataPath "$WORK/dd"
if [[ -n "$UDID" ]]; then
  xcodebuild test -scheme RemoteConsumer -destination "id=$UDID" \
    -clonedSourcePackagesDirPath "$WORK/spm" -derivedDataPath "$WORK/dd"
fi
if [[ -n "${CYL_MAX_REPOSITORY_MB:-}" ]] && [[ $((REPO_KB / 1024)) -gt "$CYL_MAX_REPOSITORY_MB" ]]; then
  echo "FAIL: repositories/ is larger than $CYL_MAX_REPOSITORY_MB MB" >&2
  exit 1
fi
echo "Remote consumer: OK"
