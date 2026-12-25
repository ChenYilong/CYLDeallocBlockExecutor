#!/usr/bin/env bash
# Checks `scripts/release.sh bump` on a copy of the files it writes: the podspec version, the plugin version, the framework's
# MARKETING_VERSION (the version of the Carthage binary), the HarmonyOS package version and every version pin of this
# repository or its mirror in README.md, docs/*.md and the skills. Then every install instruction of the Markdown files
# (Tests/check-install-versions.sh): in the repository all name s.version, and after `bump` the only old ones left are the
# registry versions that docs/Release.md says to set by hand. Usage: bash Tests/test-release-bump.sh
set -euo pipefail
cd "$(dirname "$0")/.."

work=$(mktemp -d "${TMPDIR:-/tmp}/cyl-bump.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/scripts" "$work/docs" "$work/.claude-plugin"
cp CYLDeallocBlockExecutor.podspec README.md "$work/"
cp scripts/release.sh "$work/scripts/"
cp docs/*.md "$work/docs/"
# Every other Markdown file, for the install instructions.
while IFS= read -r file; do
  [[ -f "$file" ]] || continue
  mkdir -p "$work/$(dirname "$file")"
  cp "$file" "$work/$file"
done < <(git ls-files -co --exclude-standard -- '*.md')
cp .claude-plugin/plugin.json "$work/.claude-plugin/"
project=CYLDeallocBlockExecutor.xcodeproj/project.pbxproj
har=HarmonyOS/cyldeallocblockexecutor/oh-package.json5
lock=HarmonyOS/entry/oh-package-lock.json5
mkdir -p "$work/$(dirname "$project")" "$work/$(dirname "$har")" "$work/$(dirname "$lock")"
cp "$lock" "$work/$lock"
cp "$project" "$work/$project"
chmod +x "$work/$project" # tracked as 100755; a checkout on exFAT or with core.filemode off may not show it
cp "$har" "$work/$har"
fail() {
  echo "FAIL: $1" >&2
  [[ -z "${GITHUB_ACTIONS:-}" ]] || echo "::error::$1"
  exit 1
}

# The three forms `bump` rewrites, after the URL of this repository or of its mirror: each match ends with the version.
pins() {
  (cd "$work" && grep -rhoE "github\.com/ChenYilong/CYLDeallocBlockExecutor(-Swift)?\.git(\", from: \"|\`, \`from: \"|', :tag => ')[0-9]+\.[0-9]+\.[0-9]+" \
    README.md docs .agents) || true
}

# A release pull request sets the registry versions by hand (docs/Release.md, step 1): a forgotten one fails here.
current=$(sh scripts/release.sh version)
CYL_ANNOTATE="${GITHUB_ACTIONS:-}" bash Tests/check-install-versions.sh . "$current" || fail "install instructions above do not name $current"

before=$(pins | wc -l | tr -d ' ')
[[ "$before" -gt 0 ]] || fail "no version pin found: the pattern of this test is out of date"

sh "$work/scripts/release.sh" bump 9.9.9 >/dev/null

[[ "$(sh "$work/scripts/release.sh" version)" = "9.9.9" ]] || fail "the podspec version did not move"
grep -q '"version": "9.9.9"' "$work/.claude-plugin/plugin.json" || fail "the plugin version did not move"
versions=$(grep -c 'MARKETING_VERSION = ' "$work/$project")
moved=$(grep -c 'MARKETING_VERSION = 9\.9\.9;' "$work/$project") || true
[[ "$versions" -gt 0 && "$moved" = "$versions" ]] || fail "MARKETING_VERSION moved in $moved of $versions places"
grep -q '"version": "9\.9\.9"' "$work/$har" || fail "the HarmonyOS package version did not move"
grep -q '"version": "9\.9\.9"' "$work/$lock" || fail "the HarmonyOS lock file version did not move"
[[ -x "$work/$project" ]] || fail "bump changed the file mode of the Xcode project"
after=$(pins | wc -l | tr -d ' ')
[[ "$after" = "$before" ]] || fail "the number of pins changed from $before to $after"
stale=$(pins | grep -v '9\.9\.9$' || true)
[[ -z "$stale" ]] || fail "pins not moved: $stale"

# What `bump` leaves: only registry versions, which it must not write before the upload (docs/Release.md). A new install
# instruction is either written by `bump` or added here with its reason.
skill=.agents/skills/cyl-dealloc-block-executor-integration/SKILL.md
by_hand="$skill maven
$skill npm
$skill pub
$skill skill-header
docs/Usage-Android.md maven
docs/Usage-Flutter.md pub
docs/Usage-MiniProgram.md npm
docs/Usage-ReactNative.md npm"
left=$({ bash Tests/check-install-versions.sh "$work" 9.9.9 || true; } | sed -E 's/^([^:]+):[0-9]+: ([a-z-]+) .*/\1 \2/' | sort -u)
if [[ "$left" != "$(sort <<<"$by_hand")" ]]; then
  diff <(sort <<<"$by_hand") <(echo "$left") >&2 || true
  fail "after bump the old versions differ from the list of hand-set ones (< listed, > found)"
fi

if sh "$work/scripts/release.sh" bump 9.9 >/dev/null 2>&1; then
  fail "bump accepted the version 9.9"
fi
echo "release.sh bump: OK ($before pins, podspec, plugin, Xcode project, HarmonyOS package)"
