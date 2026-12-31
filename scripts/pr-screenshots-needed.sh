#!/bin/bash
# Usage: scripts/pr-screenshots-needed.sh <base SHA> <head SHA>
# Prints `needed=true` or `needed=false` (docs/PR-Screenshots.md). stdout is read as a step output, so it holds only that
# line; every message goes to stderr. HAS_LABEL=true: the pull request has the label `needs-screenshots`.
set -euo pipefail
BASE=${1:?usage: $0 <base SHA> <head SHA>}
HEAD=${2:?usage: $0 <base SHA> <head SHA>}
PATTERN='^(Example/|\.examples/CYLDeallocBlockExecutor-Example\.xcodeproj/|scripts/(ci-screenshots|pr-screenshots-[a-z]+)\.sh$|\.github/workflows/pr-screenshots\.yml$)'

if [[ "${HAS_LABEL:-}" == true ]]; then
  echo "label needs-screenshots" >&2
  echo "needed=true"
  exit 0
fi
# Three dots: only what the pull request changed, not what the base branch received since.
changed=$(git diff --name-only --no-renames "$BASE...$HEAD")
if matched=$(grep -E "$PATTERN" <<< "$changed"); then
  echo "changed files that need screenshots:" >&2
  echo "$matched" >&2
  echo "needed=true"
else
  echo "no label and no Example or screenshot tooling change" >&2
  echo "needed=false"
fi
