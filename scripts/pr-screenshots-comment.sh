#!/bin/bash
# Usage: scripts/pr-screenshots-comment.sh
# Creates or updates the one screenshot comment of a pull request (docs/PR-Screenshots.md). It links to the run and its
# artifact; it posts no image. Needs GH_TOKEN, GITHUB_REPOSITORY, GITHUB_RUN_ID, GITHUB_SERVER_URL, PR_NUMBER, HEAD_SHA.
# ARTIFACT_URL is empty when no screenshot was produced. HEAD_REPOSITORY differs from GITHUB_REPOSITORY for a fork.
set -euo pipefail
MARKER="<!-- cyl-example-screenshots -->"
RUN_URL="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"

# Each link must be one line of the expected form: a stray message inside a captured value broke the links of
# CYLTableViewPlaceHolder's comment. `$` matches only at the end of the whole string, so a second line fails.
check_url() { # value, pattern
  [[ "$1" =~ $2 ]] || { printf 'error: unexpected link %q\n' "$1" >&2; exit 1; }
}
RUN_PATTERN='^https://github\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/actions/runs/[0-9]+$'
check_url "$RUN_URL" "$RUN_PATTERN"

BODY="$MARKER"$'\n'"### Example screenshots"$'\n\n'
if [[ -n "${ARTIFACT_URL:-}" ]]; then
  check_url "$ARTIFACT_URL" "${RUN_PATTERN%\$}/artifacts/[0-9]+\$"
  [[ "$ARTIFACT_URL" == "$RUN_URL"/artifacts/* ]] || { echo "error: the artifact link is not of this run" >&2; exit 1; }
  BODY+="[Download the screenshots]($ARTIFACT_URL) (\`Home-light.png\`, \`Home-dark.png\`)."$'\n\n'
  BODY+="From [run $GITHUB_RUN_ID]($RUN_URL), commit ${HEAD_SHA:0:7}. The link stops working when the artifact expires."$'\n'
else
  BODY+="No screenshot was produced for commit ${HEAD_SHA:0:7}; see [run $GITHUB_RUN_ID]($RUN_URL)."$'\n'
fi
printf '%s' "$BODY" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

fail() { # a fork's token is read-only: only warn there
  echo "warning: $1" >&2
  [[ "${HEAD_REPOSITORY:-$GITHUB_REPOSITORY}" != "$GITHUB_REPOSITORY" ]] && exit 0
  exit 1
}
# Only the bot's own comment is updated: anybody can write the marker.
ids=$(gh api "repos/$GITHUB_REPOSITORY/issues/$PR_NUMBER/comments" --paginate \
  --jq ".[] | select(.user.login == \"github-actions[bot]\" and (.body | startswith(\"$MARKER\"))) | .id") ||
  fail "could not list the comments"
existing=${ids%%$'\n'*}
if [[ -n "$existing" ]]; then
  gh api -X PATCH "repos/$GITHUB_REPOSITORY/issues/comments/$existing" -f body="$BODY" > /dev/null || fail "could not update the comment"
else
  gh api "repos/$GITHUB_REPOSITORY/issues/$PR_NUMBER/comments" -f body="$BODY" > /dev/null || fail "could not comment"
fi
