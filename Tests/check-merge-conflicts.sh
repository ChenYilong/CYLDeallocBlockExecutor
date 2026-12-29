#!/usr/bin/env bash
# Does <head> merge cleanly into <base>? The first check of CI (job changes of ci.yml) and of Tests/run-local-ci.sh
# (docs/instructions/ci-cd.md, "Merge-conflict gate"). Reads the repository of the current folder; needs git 2.38 or later.
# Exit 0: it merges cleanly; 1: merge conflicts, the paths are printed; 2: could not check.
# Usage: bash Tests/check-merge-conflicts.sh <base> <head>
set -uo pipefail
[[ $# -eq 2 ]] || { echo "usage: $0 <base> <head>" >&2; exit 2; }
for rev in "$1" "$2"; do
  git rev-parse -q --verify "$rev^{commit}" > /dev/null || { echo "error: cannot check for merge conflicts: no commit $rev here" >&2; exit 2; }
done
# merge-tree writes no commit and leaves the working tree and the index alone. Its first line is the tree, then the paths.
out=$(git merge-tree --write-tree --name-only --no-messages "$1" "$2")
rc=$?
case $rc in
  0) echo "no merge conflicts: $2 merges cleanly into $1" ;;
  1)
    echo "error: merge conflicts: $2 does not merge cleanly into $1. Bring the base branch into yours and solve them in:" >&2
    tail -n +2 <<< "$out" >&2
    exit 1 ;;
  *) echo "error: cannot check for merge conflicts (git merge-tree exit $rc)" >&2; exit 2 ;;
esac
