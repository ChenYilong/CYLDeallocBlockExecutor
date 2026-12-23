#!/bin/bash
# Checks that Package.swift (Swift Package Manager) and CYLDeallocBlockExecutor.podspec (CocoaPods) describe the same
# library: the iOS version, the source folder and the Swift language version. Run it from any folder.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PKG="$ROOT/Package.swift"
SPEC="$ROOT/CYLDeallocBlockExecutor.podspec"
fail=0
check() { # name, package value, podspec value
  local name=$1 package=$2 podspec=$3
  if [[ "$package" == "$podspec" ]]; then echo "OK   $name: $package"; else echo "FAIL $name: Package.swift '$package', podspec '$podspec'" >&2; fail=1; fi
}
pkg_ios="$(sed -n 's/.*\.iOS(\.v\([0-9]*\)).*/\1/p' "$PKG" | head -1)"
spec_ios="$(sed -n "s/.*s\.platform *= *:ios, *'\([0-9]*\)\(\.[0-9]*\)*'.*/\1/p" "$SPEC" | head -1)"
check "iOS deployment target (major)" "$pkg_ios" "$spec_ios"
pkg_path="$(sed -n 's/.*path: *"\([^"]*\)".*/\1/p' "$PKG" | head -1)"
spec_path="$(sed -n "s/.*s\.source_files *= *'\([^/]*\)\/\*\*\/\*\.swift'.*/\1/p" "$SPEC" | head -1)"
check "source folder" "$pkg_path" "$spec_path"
# The language mode: an explicit swiftLanguageModes / swiftLanguageVersions, else 6 from tools 6, else 5.
tools_major="$(sed -n 's#^// swift-tools-version: *\([0-9]*\)\..*#\1#p' "$PKG" | head -1)"
# Several modes, e.g. [.v5, .v6]: the package builds in the highest one. Both `.v6` and `.version("6")` count.
mode="$(sed -n 's/.*swiftLanguage[A-Za-z]*: *\[\([^]]*\)\].*/\1/p' "$PKG" | grep -oE '\.v[0-9]+|\.version\(" *[0-9]+' | grep -oE '[0-9]+' | sort -n | tail -1 || true)"
if [[ -z "$mode" ]]; then if [[ "$tools_major" -ge 6 ]]; then mode=6; else mode=5; fi; fi
spec_swift_major="$(sed -n "s/.*s\.swift_version *= *'\([0-9]*\)\(\.[0-9]*\)*'.*/\1/p" "$SPEC" | head -1)"
check "Swift language mode (major)" "$mode" "$spec_swift_major"
[[ -d "$ROOT/$pkg_path" ]] || { echo "FAIL source folder '$pkg_path' does not exist" >&2; fail=1; }
# The podspec's own fields, read as text (no CocoaPods needed).
field() { local key="$1"; sed -n "s/^ *s\.$key *= *[\"']\([^\"']*\)[\"'].*/\1/p" "$SPEC" | head -1; }
check "name" "$(sed -n 's/^ *name: *"\([^"]*\)".*/\1/p' "$PKG" | head -1)" "$(field name)"
check "source URL" "$(sed -n "s/^SPM_URL='\(.*\)'/\1/p" "$ROOT/scripts/release.sh")" "$(sed -n 's/.*:git *=> *"\([^"]*\)".*/\1/p' "$SPEC" | head -1)"
check "version" "$(sh "$ROOT/scripts/release.sh" version)" "$(field version)"
# Claude Code caches a plugin by its version: a plugin.json left behind ships an update nobody gets.
plugin_version="$(sed -n 's/^.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$ROOT/.claude-plugin/plugin.json" | head -1)"
release_version="$(sh "$ROOT/scripts/release.sh" version)"
if [[ "$plugin_version" == "$release_version" ]]; then echo "OK   plugin version: $plugin_version"
else echo "FAIL plugin version: .claude-plugin/plugin.json '$plugin_version', s.version '$release_version'" >&2; fail=1; fi
if [[ -f "$ROOT/LICENSE" ]] && grep -q ":file => 'LICENSE'" "$SPEC"; then echo "OK   license file"; else echo "FAIL license file" >&2; fail=1; fi
# Attributes `pod lib lint` required.
for key in summary homepage; do
  if [[ -n "$(field "$key")" ]]; then echo "OK   $key"; else echo "FAIL podspec has no $key" >&2; fail=1; fi
done
if grep -Eq '^ *s\.authors? *=' "$SPEC"; then echo "OK   author"; else echo "FAIL podspec has no author" >&2; fail=1; fi
if grep -Eq '^ *s\.source *=.*:tag *=> *s\.version' "$SPEC"; then echo "OK   source tag follows s.version"; else echo "FAIL s.source has no ':tag => s.version'" >&2; fail=1; fi
# Same file set: everything tracked under the package's target folder is a .swift file, which the podspec's glob takes.
tracked="$(git -C "$ROOT" ls-files -- "$pkg_path")"
other="$(printf '%s\n' "$tracked" | grep -v '\.swift$' || true)"
if [[ -z "$tracked" ]]; then echo "FAIL no tracked file under '$pkg_path'" >&2; fail=1
elif [[ -n "$other" ]]; then echo "FAIL not in the podspec's *.swift glob: $other" >&2; fail=1
else echo "OK   same source files: $(printf '%s\n' "$tracked" | wc -l | tr -d ' ') Swift files"; fi
if grep -Eq '^ *(exclude|sources):' "$PKG"; then echo "FAIL Package.swift narrows its sources; compare them by hand" >&2; fail=1; fi
exit "$fail"
