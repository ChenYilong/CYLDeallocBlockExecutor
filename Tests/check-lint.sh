#!/usr/bin/env bash
# The lint checks of CI (job shellcheck of ci.yml, job shellcheck of Tests/run-local-ci.sh); how to add a rule: lint/README.md.
#   1. the samples of every rule in lint/tests: the bad one is reported, the good one is not
#   2. ast-grep with lint/rules on the sources
#   3. shellcheck on every .sh file of the repository
# Under GitHub Actions the findings are annotations. Exit 0: clean; 1: findings or a failed sample; 2: a tool could not run.
# Usage: bash Tests/check-lint.sh
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 2
ast_grep=$(bash Tests/lint-tool.sh ast-grep) || exit 2
shellcheck=$(bash Tests/lint-tool.sh shellcheck) || exit 2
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

echo "== rule samples"
(cd "$work/repo" && "$ast_grep" test -c lint/sgconfig.yml --skip-snapshot-tests) || fail "ast-grep rule samples"
for rule in "$work"/repo/lint/rules/*.yml; do
  id=$(basename "$rule" .yml)
  test_file="$work/repo/lint/tests/$id-test.yml"
  { [[ -f "$test_file" ]] && grep -q '^valid:' "$test_file" && grep -q '^invalid:' "$test_file"; } ||
    fail "$id needs a good and a bad sample in lint/tests/$id-test.yml"
  # A rule of another severity reports without failing the scan; a `files:` pattern that matches nothing checks nothing.
  grep -qx 'severity: error' "$rule" || fail "$id needs the line 'severity: error'"
  grep -q '^files:' "$rule" || fail "$id needs a files: line"
  if grep -qv '^files: \[".*"\]$' < <(grep '^files:' "$rule"); then fail "$id: write files: as a one-line list of quoted patterns"; fi
  while IFS= read -r pattern; do
    [[ -n "$(git ls-files -- ":(glob)$pattern")" ]] || fail "$id: the files pattern $pattern matches no file"
  done < <(grep '^files:' "$rule" | grep -oE '"[^"]+"' | tr -d '"')
done
"$shellcheck" lint/tests/shellcheck/good.sample || fail "shellcheck reports the good sample"
if "$shellcheck" lint/tests/shellcheck/bad.sample >/dev/null; then fail "shellcheck does not report the bad sample"; fi
bash Tests/check-install-versions.sh lint/tests/install-versions/good 2.0.0 || fail "check-install-versions reports the good sample"
bash Tests/check-install-versions.sh lint/tests/install-versions/bad 2.0.0 >/dev/null
[[ $? -eq 1 ]] || fail "check-install-versions does not report the bad sample"

echo "== ast-grep"
format=()
[[ -z "${GITHUB_ACTIONS:-}" ]] || format=(--format github)
(cd "$work/repo" && "$ast_grep" scan -c lint/sgconfig.yml ${format[@]+"${format[@]}"} .)
rc=$?
# 0: clean; 1: findings; anything else: the scan itself failed (a broken rule, for example).
case $rc in
  0) ;;
  1) fail "ast-grep findings" ;;
  *) echo "error: ast-grep scan exit $rc" >&2; exit 2 ;;
esac

echo "== shellcheck"
scripts=()
for file in "${files[@]}"; do [[ "$file" == *.sh ]] && scripts+=("$file"); done
echo "${#scripts[@]} scripts"
report=$("$shellcheck" -f gcc "${scripts[@]}")
rc=$?
case $rc in
  0) ;;
  1)
    echo "$report"
    if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
      sed -nE 's/^([^:]+):([0-9]+):([0-9]+): [a-z]+: (.*)$/::error file=\1,line=\2,col=\3::\4/p' <<<"$report"
    fi
    fail "shellcheck findings" ;;
  *) echo "error: shellcheck exit $rc" >&2; exit 2 ;;
esac

[[ $failed -eq 0 ]] && echo "lint: OK"
exit $failed
