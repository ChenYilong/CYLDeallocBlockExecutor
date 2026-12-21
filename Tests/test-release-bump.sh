#!/usr/bin/env bash
# Checks `scripts/release.sh bump` on a copy of the files it writes: the podspec version, the plugin version and every
# version pin of this repository or its mirror in README.md, docs/*.md and the skills. Usage: bash Tests/test-release-bump.sh
set -euo pipefail
cd "$(dirname "$0")/.."

work=$(mktemp -d "${TMPDIR:-/tmp}/cyl-bump.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/scripts" "$work/docs" "$work/.claude-plugin"
cp CYLDeallocBlockExecutor.podspec README.md "$work/"
cp scripts/release.sh "$work/scripts/"
cp docs/*.md "$work/docs/"
cp .claude-plugin/plugin.json "$work/.claude-plugin/"
for skill in .agents/skills/*/SKILL.md; do
  mkdir -p "$work/$(dirname "$skill")"
  cp "$skill" "$work/$skill"
done

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

# The three forms `bump` rewrites, after the URL of this repository or of its mirror: each match ends with the version.
pins() {
  (cd "$work" && grep -rhoE "github\.com/ChenYilong/CYLDeallocBlockExecutor(-Swift)?\.git(\", from: \"|\`, \`from: \"|', :tag => ')[0-9]+\.[0-9]+\.[0-9]+" \
    README.md docs .agents) || true
}

before=$(pins | wc -l | tr -d ' ')
[[ "$before" -gt 0 ]] || fail "no version pin found: the pattern of this test is out of date"

sh "$work/scripts/release.sh" bump 9.9.9 >/dev/null

[[ "$(sh "$work/scripts/release.sh" version)" = "9.9.9" ]] || fail "the podspec version did not move"
grep -q '"version": "9.9.9"' "$work/.claude-plugin/plugin.json" || fail "the plugin version did not move"
after=$(pins | wc -l | tr -d ' ')
[[ "$after" = "$before" ]] || fail "the number of pins changed from $before to $after"
stale=$(pins | grep -v '9\.9\.9$' || true)
[[ -z "$stale" ]] || fail "pins not moved: $stale"

if sh "$work/scripts/release.sh" bump 9.9 >/dev/null 2>&1; then
  fail "bump accepted the version 9.9"
fi
echo "release.sh bump: OK ($before pins, podspec, plugin)"
