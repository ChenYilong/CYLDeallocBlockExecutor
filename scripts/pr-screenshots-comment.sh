#!/bin/bash
# Usage: scripts/pr-screenshots-comment.sh
# Creates or updates the one screenshot comment of a pull request (docs/PR-Screenshots.md), in the layout of
# CollectionViewClassifyMenu's comment (scripts/ci-screenshot-comment.sh there): the commit and the run, an HTML table of the
# four images with the name under each (four per row), and a footer with the artifact and the image repository commit.
# Needs GH_TOKEN, GITHUB_REPOSITORY, GITHUB_RUN_ID, GITHUB_SERVER_URL, PR_NUMBER, HEAD_SHA. ARTIFACT_URL is empty when no
# screenshot was produced. IMAGE_SHA is the image repository commit of the images (empty when none was uploaded). HEAD_REPOSITORY
# differs from GITHUB_REPOSITORY for a fork. A run whose commit is no longer the pull request head writes nothing at all.
set -euo pipefail
MARKER="<!-- cyl-example-screenshots -->"
RUN_URL="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"

# Each link must be one line of the expected form: a stray message inside a captured value broke the links of
# CYLTableViewPlaceHolder's comment. `$` matches only at the end of the whole string, so a second line fails.
check_url() { # value, pattern
  [[ "$1" =~ $2 ]] || { printf 'error: unexpected link %q\n' "$1" >&2; exit 1; }
}
SHA_PATTERN='^[0-9a-f]{40}$'
RUN_PATTERN='^https://github\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/actions/runs/[0-9]+$'
check_url "$RUN_URL" "$RUN_PATTERN"
[[ "$HEAD_SHA" =~ $SHA_PATTERN ]] || { echo "error: HEAD_SHA is not a commit" >&2; exit 1; }

# A run writes only while its commit is still the head of the pull request: a newer run of the head writes the comment.
# The check comes before the job summary too, so a superseded run writes nothing. The concurrency group of the job keeps the
# comment jobs in order; this check covers a run that reaches the comment later. It reads the head with the job's token.
fail() { # a fork's token is read-only: only warn there
  echo "warning: $1" >&2
  [[ "${HEAD_REPOSITORY:-$GITHUB_REPOSITORY}" != "$GITHUB_REPOSITORY" ]] && exit 0
  exit 1
}
current=$(gh api "repos/$GITHUB_REPOSITORY/pulls/$PR_NUMBER" --jq .head.sha) || current=""
[[ "$current" =~ $SHA_PATTERN ]] || fail "could not read the pull request head"
if [[ "$current" != "$HEAD_SHA" ]]; then
  echo "The pull request head is $current, not $HEAD_SHA: a newer run writes the comment; this run does not." >&2
  exit 0
fi

BODY="$MARKER"$'\n'"### Example screenshots"$'\n\n'"Commit $HEAD_SHA, [run $GITHUB_RUN_ID]($RUN_URL)."$'\n\n'
if [[ -n "${ARTIFACT_URL:-}" ]]; then
  check_url "$ARTIFACT_URL" "${RUN_PATTERN%\$}/artifacts/[0-9]+\$"
  [[ "$ARTIFACT_URL" == "$RUN_URL"/artifacts/* ]] || { echo "error: the artifact link is not of this run" >&2; exit 1; }
  FOOTER="Full size: [the screenshot artifact]($ARTIFACT_URL) (stops working when it expires)."
  if [[ "${IMAGES_UPLOADED:-}" == true ]]; then
    [[ "${IMAGE_SHA:-}" =~ $SHA_PATTERN ]] || { echo "error: the image repository commit is not a commit" >&2; exit 1; }
    BASE_URL="https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets"
    # `?v=`: the image repository commit that holds the pictures. New pictures give new URLs, so that GitHub's image cache
    # does not show the old ones. CollectionViewClassifyMenu's links have no `?v=`; this is a deliberate difference.
    IMAGE_PATTERN='^https://raw\.githubusercontent\.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/ci-pr-[0-9]+-(Home|Log)-(light|dark)\.png\?v=[0-9a-f]{7}$'
    # Four images per row, the name under each (CVCM's layout). One row: the run has four images.
    TABLE=$'<table>\n<tr>'
    for name in Home-light Home-dark Log-light Log-dark; do
      url="$BASE_URL/ci-pr-$PR_NUMBER-$name.png?v=${IMAGE_SHA:0:7}"
      check_url "$url" "$IMAGE_PATTERN"
      TABLE+=$'\n'"<td><img src=\"$url\" width=\"180\" alt=\"$name\"><br>$name</td>"
    done
    TABLE+=$'\n</tr>\n</table>'
    BODY+="$TABLE"$'\n\n'
    BODY+="The image links follow \`master\` of ChenYilong/ChenYilong and are not pinned to a commit: a later run overwrites them. $FOOTER Images of this run: [$IMAGE_SHA](https://github.com/ChenYilong/ChenYilong/commit/$IMAGE_SHA)."$'\n'
  else
    BODY+="The images were not uploaded to the image repository; see the artifact."$'\n\n'
    BODY+="$FOOTER"$'\n'
  fi
else
  BODY+="No screenshot was produced for commit $HEAD_SHA; see [run $GITHUB_RUN_ID]($RUN_URL)."$'\n'
fi
printf '%s' "$BODY" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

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
