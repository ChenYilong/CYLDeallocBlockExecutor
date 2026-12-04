#!/bin/bash
# Usage: Tests/test-ci-changes.sh [<ci-changes.sh to test>]     (default: Tests/ci-changes.sh)
# Each case builds a scratch repository and a fake `gh` that prints $GREEN, the commits whose CI run "succeeded".
# Here the green list is the input under test. Prints one line per case; exits 1 when a case fails.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="${1:-$HERE/ci-changes.sh}"
SCRIPT="$(cd "$(dirname "$SCRIPT")" && pwd)/$(basename "$SCRIPT")"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ci-changes-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/bin"
# shellcheck disable=SC2016
printf '#!/bin/sh\nprintf "%%s\\n" $GREEN\n' > "$WORK/bin/gh"
chmod +x "$WORK/bin/gh"
FAILED=0

new_repo() {
  rm -rf "$WORK/r"; mkdir -p "$WORK/r/Tests"; cd "$WORK/r" || exit 1
  git init -q -b main
  git config user.name t; git config user.email t@example.invalid
  cp "$SCRIPT" Tests/ci-changes.sh; cp "$HERE/ci-docs-only.sh" Tests/ci-docs-only.sh   # untracked: never in a diff
}
commit() { local file="$1" text="$2"; mkdir -p "$(dirname "$file")"; echo "$text" >> "$file"; git add "$file"; git commit -q -m "$file $text"; git rev-parse HEAD; }
# check <name> <expected code> <event> <head> <base> <before> <green commits>
check() {
  local name="$1" expected="$2" event="$3" head="$4" base="$5" before="$6" green="$7" got
  got="$(env PATH="$WORK/bin:$PATH" GITHUB_REPOSITORY=o/r GITHUB_EVENT_NAME="$event" HEAD_SHA="$head" BASE_SHA="$base" BEFORE="$before" GREEN="$green" \
    bash Tests/ci-changes.sh ci.yml 2> /dev/null)"
  if [[ "$got" == "code=$expected" ]]; then echo "ok   $name"; else echo "FAIL $name (expected code=$expected, got $got)"; FAILED=1; fi
}

# a: a merge commit with the same files as its green pull request head (second parent)
new_repo; A=$(commit src/a 1); git switch -q -c pr; P=$(commit src/a 2); git switch -q main; git merge -q --no-ff pr -m M; M=$(git rev-parse HEAD)
check "a merge, same files as the green PR head" false push "$M" "" "$A" "$P"
# b: the merge has no green run of its own; a documents commit on top
D=$(commit README.md d)
check "b docs on a merge whose second parent is green" false push "$D" "" "$M" "$P"
# a2: an empty commit on a green commit
new_repo; G=$(commit src/a 1); git commit -q --allow-empty -m e; E=$(git rev-parse HEAD)
check "a2 same files as a green commit" false push "$E" "" "$G" "$G"
# c: the base got untested code; merge of base and green PR head
new_repo; commit src/a 1 > /dev/null; git switch -q -c pr; P=$(commit src/p 1); git switch -q main; A2=$(commit src/b 2); git merge -q --no-ff pr -m M
check "c base got code, then merge" true push "$(git rev-parse HEAD)" "" "$A2" "$P"
# d: green, code (green), revert, docs: the older green commit has the head's code
new_repo; G1=$(commit src/a 1); C=$(commit src/b 1); git revert --no-edit "$C" > /dev/null; R=$(git rev-parse HEAD); D=$(commit README.md d)
check "d an older green commit has the same code" false push "$D" "" "$R" "$G1 $C"
# e: code that never passed, then docs (the floor)
new_repo; G=$(commit src/a 1); X=$(commit src/a 2); D=$(commit README.md d)
check "e docs on untested code" true push "$D" "" "$X" "$G"
# f: documents-only pull request with no green run anywhere
new_repo; B=$(commit src/a 1); git switch -q -c pr; H=$(commit README.md d)
check "f docs-only PR, no green run" true pull_request "$H" "$B" "" ""
# g: the base moved on and is green, the merge base's own code never passed
new_repo; commit src/a 1 > /dev/null; MB=$(commit src/a 2); git switch -q -c pr; H=$(commit README.md d); git switch -q main; B=$(commit src/z 1)
check "g untested merge base, green moved base" true pull_request "$H" "$B" "" "$B"
: "$MB"
# h: documents on a green commit
new_repo; G=$(commit src/a 1); D=$(commit docs/x.md d)
check "h docs on a green commit" false push "$D" "" "$G" "$G"
check "manual run" true workflow_dispatch "$D" "" "" "$G"
# i: a script renamed into docs/
new_repo; G=$(commit src/run.sh 1); mkdir -p docs; git mv src/run.sh docs/run.md; git commit -q -m mv
check "i script renamed into docs/" true push "$(git rev-parse HEAD)" "" "$G" "$G"
exit "$FAILED"
