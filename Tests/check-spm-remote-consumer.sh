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
START="$(date +%s)"
xcodebuild -resolvePackageDependencies -clonedSourcePackagesDirPath "$WORK/spm" -disablePackageRepositoryCache
echo "Resolved cold in $(( $(date +%s) - START )) s"
REPO_KB="$(du -sk "$WORK"/spm/repositories/CYLDeallocBlockExecutor-* | awk '{s+=$1} END {print s}')"
CHECKOUT_KB="$(du -sk "$WORK/spm/checkouts/CYLDeallocBlockExecutor" | awk '{print $1}')"
echo "repositories/ of this package: $((REPO_KB / 1024)) MB; checkouts/: $((CHECKOUT_KB / 1024)) MB"
xcodebuild build -scheme RemoteConsumer -destination 'generic/platform=iOS Simulator' \
  -clonedSourcePackagesDirPath "$WORK/spm" -derivedDataPath "$WORK/dd"
if [ -n "$UDID" ]; then
  xcodebuild test -scheme RemoteConsumer -destination "id=$UDID" \
    -clonedSourcePackagesDirPath "$WORK/spm" -derivedDataPath "$WORK/dd"
fi
if [ -n "${CYL_MAX_REPOSITORY_MB:-}" ] && [ $((REPO_KB / 1024)) -gt "$CYL_MAX_REPOSITORY_MB" ]; then
  echo "FAIL: repositories/ is larger than $CYL_MAX_REPOSITORY_MB MB" >&2
  exit 1
fi
echo "Remote consumer: OK"
