#!/bin/bash
# Usage (in a workflow's `changes` job): Tests/ci-changes.sh <workflow file>
#   env: GH_TOKEN, GITHUB_REPOSITORY, GITHUB_EVENT_NAME, HEAD_SHA (pull_request.head.sha || sha)
# Prints `code=true` or `code=false` (append it to $GITHUB_OUTPUT); the reason goes to stderr.
#
# Decides whether the CI jobs run (docs/instructions/ci-cd.md, "Documents-only changes skip the CI jobs"): `code=false` only when
# some commit of the head's history (any parent, the head itself) has a successful completed run of the same workflow and the head
# differs from it in documents only (Tests/ci-docs-only.sh) or not at all. Every green commit within REFERENCE_DEPTH is tried, not
# only the nearest. So code that no green run tested is never skipped. No such commit, or a manual run: CI runs.
# Walk and identical-files check adapted from CYLSearchViewController (pull request 24, commit 4c781d8a).
# Cases: Tests/test-ci-changes.sh.
set -uo pipefail

WORKFLOW="${1:?usage: Tests/ci-changes.sh <workflow file>}"
REFERENCE_DEPTH="${REFERENCE_DEPTH:-50}"
cd "$(dirname "$0")/.." || exit 1
decide() { echo "Run the CI jobs: $1 ($2)" >&2; echo "code=$1"; exit 0; }

[[ "${GITHUB_EVENT_NAME:-}" == "workflow_dispatch" ]] && decide true "manual run"
HEAD_SHA="$(git rev-parse "${HEAD_SHA:-HEAD}^{commit}" 2> /dev/null)" || decide true "head not found"

# Commits with a successful completed run of this workflow (the newest 100 such runs).
GREEN="$(gh api "repos/$GITHUB_REPOSITORY/actions/workflows/$WORKFLOW/runs?status=success&per_page=100" \
  --jq '.workflow_runs[].head_sha' 2> /dev/null | sort -u)"

NEAREST=""
for c in $(git rev-list --date-order --max-count="$REFERENCE_DEPTH" "$HEAD_SHA" 2> /dev/null); do
  printf '%s\n' "$GREEN" | grep -qx "$c" || continue
  [[ -n "$NEAREST" ]] || NEAREST="$c"
  if git diff --no-renames --quiet "$c" "$HEAD_SHA" 2> /dev/null || [[ "$(bash Tests/ci-docs-only.sh "$c" "$HEAD_SHA")" == "docs_only=true" ]]; then
    decide false "documents only or same files since $c, whose $WORKFLOW run succeeded; head $HEAD_SHA"
  fi
done
if [[ -n "$NEAREST" ]]; then
  decide true "code changed since every commit with a successful $WORKFLOW run, the nearest is $NEAREST; head $HEAD_SHA"
fi
decide true "no commit with a successful $WORKFLOW run among the last $REFERENCE_DEPTH; head $HEAD_SHA"
