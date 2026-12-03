#!/bin/sh
# Makes this checkout available to the iOS Example as the local package CYLDeallocBlockExecutor-Swift. SwiftPM identifies a
# package by the last path component, so the local package replaces CYLTabBarController-Swift's dependency on the mirror.
set -e
cd "$(dirname "$0")/.."
mkdir -p .example-packages
ln -sfn .. .example-packages/CYLDeallocBlockExecutor-Swift
echo "linked .example-packages/CYLDeallocBlockExecutor-Swift"
