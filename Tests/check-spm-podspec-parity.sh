#!/bin/bash
# Checks that Package.swift (Swift Package Manager) and CYLDeallocBlockExecutor.podspec (CocoaPods) describe the same
# library: the iOS version, the source folder and the Swift language version. Run it from any folder.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PKG="$ROOT/Package.swift"
SPEC="$ROOT/CYLDeallocBlockExecutor.podspec"
fail=0
check() { # name, package value, podspec value
  if [[ "$2" == "$3" ]]; then echo "OK   $1: $2"; else echo "FAIL $1: Package.swift '$2', podspec '$3'" >&2; fail=1; fi
}
pkg_ios="$(sed -n 's/.*\.iOS(\.v\([0-9]*\)).*/\1/p' "$PKG" | head -1)"
spec_ios="$(sed -n "s/.*s\.platform *= *:ios, *'\([0-9]*\)\(\.[0-9]*\)*'.*/\1/p" "$SPEC" | head -1)"
check "iOS deployment target (major)" "$pkg_ios" "$spec_ios"
pkg_path="$(sed -n 's/.*path: *"\([^"]*\)".*/\1/p' "$PKG" | head -1)"
spec_path="$(sed -n "s/.*s\.source_files *= *'\([^/]*\)\/\*\*\/\*\.swift'.*/\1/p" "$SPEC" | head -1)"
check "source folder" "$pkg_path" "$spec_path"
tools_major="$(sed -n 's#^// swift-tools-version: *\([0-9]*\)\..*#\1#p' "$PKG" | head -1)"
spec_swift_major="$(sed -n "s/.*s\.swift_version *= *'\([0-9]*\)\(\.[0-9]*\)*'.*/\1/p" "$SPEC" | head -1)"
check "Swift language mode (major)" "$tools_major" "$spec_swift_major"
[[ -d "$ROOT/$pkg_path" ]] || { echo "FAIL source folder '$pkg_path' does not exist" >&2; fail=1; }
# The podspec's own fields, read as text (no CocoaPods needed).
field() { local key="$1"; sed -n "s/^ *s\.$key *= *[\"']\([^\"']*\)[\"'].*/\1/p" "$SPEC" | head -1; }
check "name" "$(sed -n 's/^ *name: *"\([^"]*\)".*/\1/p' "$PKG" | head -1)" "$(field name)"
check "source URL" "$(sed -n "s/^SPM_URL='\(.*\)'/\1/p" "$ROOT/scripts/release.sh")" "$(sed -n 's/.*:git *=> *"\([^"]*\)".*/\1/p' "$SPEC" | head -1)"
check "version" "$(sh "$ROOT/scripts/release.sh" version)" "$(field version)"
if [[ -f "$ROOT/LICENSE" ]] && grep -q ":file => 'LICENSE'" "$SPEC"; then echo "OK   license file"; else echo "FAIL license file" >&2; fail=1; fi
exit "$fail"
