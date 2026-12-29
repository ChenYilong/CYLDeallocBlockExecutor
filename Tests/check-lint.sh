#!/usr/bin/env bash
# The lint checks of CI and of Tests/run-local-ci.sh; the profile, the gate and how to add a rule: lint/README.md.
#   core (ubuntu job shellcheck): ast-grep with lint/rules, and the linters of lint/profile.json that run on Linux
#   dart (job flutter): dart analyze with the pinned Flutter
#   apple (job build, macOS): SwiftLint and clang-tidy
# Every group first runs its samples: each rule reports its bad one and stays silent on its good one.
# Under GitHub Actions the findings are annotations. Exit 0: clean; 1: findings or a failed sample; 2: a tool could not run.
# Usage: bash Tests/check-lint.sh [core|dart|apple ...]   (no argument: all)
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 2
groups=("$@")
[[ $# -gt 0 ]] || groups=(all)
core=0
for group in "${groups[@]}"; do
  case "$group" in
    core|all) core=1 ;;
    dart|apple) ;;
    *) echo "usage: $0 [core|dart|apple ...]" >&2; exit 2 ;;
  esac
done
command -v node > /dev/null || { echo "error: node is not installed" >&2; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/cyl-lint.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
failed=0
fail() { echo "FAIL $1" >&2; failed=1; }

# ast-grep reads a copy of the files git knows: on an exFAT or network volume macOS keeps `._*` files beside the rules,
# and ast-grep stops at them.
files=()
while IFS= read -r -d '' file; do
  [[ -e "$file" || -L "$file" ]] && files+=("$file")
done < <(git ls-files -co --exclude-standard -z)
[[ ${#files[@]} -gt 0 ]] || { echo "error: git lists no file" >&2; exit 2; }
mkdir "$work/repo"
# The list goes to one tar: xargs could split a long list into two archives, and the second would be lost.
printf '%s\0' "${files[@]}" | COPYFILE_DISABLE=1 tar -cf - --null -T - | tar -xf - -C "$work/repo" || exit 2

run_core() {
ast_grep=$(bash Tests/lint-tool.sh ast-grep) || exit 2
echo "== lint output"
node --test Tests/test-lint-annotations.mjs || fail "lint output can hold a workflow command"
node --test Tests/test-lint-markup.mjs || fail "the WXML and WXSS checks"
echo "== rule samples"
(cd "$work/repo" && "$ast_grep" test -c lint/sgconfig.yml --skip-snapshot-tests) || fail "ast-grep rule samples"
# The severities of the ast-grep rules come from the profile: `id severity` per line.
levels=$(node -e 'const p=require("./lint/profile.json"); for (const [id, s] of Object.entries(p.languages["ast-grep"].rules)) console.log(id, s)') || exit 2
flags=()
while read -r id severity; do
  [[ -f "lint/rules/$id.yml" ]] || fail "lint/profile.json names $id, which lint/rules does not hold"
  flags+=("--$severity=$id")
done <<< "$levels"
for rule in "$work"/repo/lint/rules/*.yml; do
  id=$(basename "$rule" .yml)
  test_file="$work/repo/lint/tests/$id-test.yml"
  { [[ -f "$test_file" ]] && grep -q '^valid:' "$test_file" && grep -q '^invalid:' "$test_file"; } ||
    fail "$id needs a good and a bad sample in lint/tests/$id-test.yml"
  grep -q "^$id " <<< "$levels" || fail "$id needs a severity in lint/profile.json"
  # A `files:` pattern that matches nothing checks nothing.
  grep -q '^files:' "$rule" || fail "$id needs a files: line"
  if grep -qv '^files: \[".*"\]$' < <(grep '^files:' "$rule"); then fail "$id: write files: as a one-line list of quoted patterns"; fi
  while IFS= read -r pattern; do
    [[ -n "$(git ls-files -- ":(glob)$pattern")" ]] || fail "$id: the files pattern $pattern matches no file"
  done < <(grep '^files:' "$rule" | grep -oE '"[^"]+"' | tr -d '"')
done
bash Tests/check-install-versions.sh lint/tests/install-versions/good 2.0.0 || fail "check-install-versions reports the good sample"
bash Tests/check-install-versions.sh lint/tests/install-versions/bad 2.0.0 >/dev/null
[[ $? -eq 1 ]] || fail "check-install-versions does not report the bad sample"

echo "== ast-grep"
format=()
[[ -z "${GITHUB_ACTIONS:-}" ]] || format=(--format github)
(cd "$work/repo" && "$ast_grep" scan -c lint/sgconfig.yml "${flags[@]}" ${format[@]+"${format[@]}"} .)
rc=$?
# 0: clean; 1: findings; anything else: the scan itself failed (a broken rule, for example).
case $rc in
  0) ;;
  1) fail "ast-grep findings" ;;
  *) echo "error: ast-grep scan exit $rc" >&2; exit 2 ;;
esac
}
[[ $core -eq 0 ]] || run_core

node Tests/lint.mjs "$work/repo" "${groups[@]}"
rc=$?
case $rc in
  0) ;;
  1) failed=1 ;;
  *) exit 2 ;;
esac

[[ $failed -eq 0 ]] && echo "lint: OK"
exit $failed
