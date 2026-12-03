#!/bin/bash
# Usage (in the workflow's `changes` job): Tests/ci-changes.sh
#   env: GITHUB_EVENT_NAME, HEAD_SHA (pull_request.head.sha || sha), BASE_SHA (pull_request.base.sha), BEFORE (push: event.before)
# Prints `code=true` or `code=false` (append it to $GITHUB_OUTPUT).
#
# Documents-only changes skip the CI jobs (docs/instructions/ci-cd.md). The decision looks only at the files of the change itself:
# a pull request's files since its merge base, or a push's files since `before`. It does not ask for an earlier successful run:
# that condition (until 2026-12-04) could never be met while one job stayed red or macOS runs stayed queued, so every
# documents-only change ran the full CI. Anything unknown, and a manual run, means `code=true`.
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
decide() { echo "Run the CI jobs: $1 ($2)" >&2; echo "code=$1"; exit 0; }

[ "${GITHUB_EVENT_NAME:-}" = "workflow_dispatch" ] && decide true "manual run"
HEAD_SHA="$(git rev-parse "${HEAD_SHA:-HEAD}^{commit}" 2> /dev/null)" || decide true "head not found"

case "${GITHUB_EVENT_NAME:-}" in
  pull_request)
    REF="$(git merge-base "${BASE_SHA:-}" "$HEAD_SHA" 2> /dev/null)" || decide true "no merge base with '${BASE_SHA:-}'"
    KIND="merge base" ;;
  push)
    # An empty, all-zero or unknown `before`, or one that is not an ancestor of the head (a force push), runs the CI.
    REF="${BEFORE:-}"
    git merge-base --is-ancestor "$REF" "$HEAD_SHA" 2> /dev/null || decide true "'$REF' is not an earlier commit of $HEAD_SHA"
    KIND="before" ;;
  *) decide true "unknown event '${GITHUB_EVENT_NAME:-}'" ;;
esac

if [ "$(bash Tests/ci-docs-only.sh "$REF" "$HEAD_SHA")" = "docs_only=true" ]; then
  decide false "documents only since $REF, the $KIND; head $HEAD_SHA"
fi
decide true "code changed since $REF, the $KIND; head $HEAD_SHA"
