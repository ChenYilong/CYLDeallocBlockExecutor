#!/bin/bash
# Usage: scripts/pr-screenshots-comment.sh
# Creates or updates the one screenshot comment of a pull request (docs/PR-Screenshots.md). It shows the images of the
# image repository (when IMAGES_UPLOADED=true) and links to the run and its artifact. Needs GH_TOKEN, GITHUB_REPOSITORY, GITHUB_RUN_ID, GITHUB_SERVER_URL, PR_NUMBER, HEAD_SHA.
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
check_url "$HEAD_SHA" '^[0-9a-f]{40}$'
# The first line of the body, as in CollectionViewClassifyMenu's comment: the commit and the run.
BODY+="Commit $HEAD_SHA, [run $GITHUB_RUN_ID]($RUN_URL)."$'\n\n'
if [[ -n "${ARTIFACT_URL:-}" ]]; then
  check_url "$ARTIFACT_URL" "${RUN_PATTERN%\$}/artifacts/[0-9]+\$"
  [[ "$ARTIFACT_URL" == "$RUN_URL"/artifacts/* ]] || { echo "error: the artifact link is not of this run" >&2; exit 1; }
  if [[ "${IMAGES_UPLOADED:-}" == true ]]; then
    BASE_URL="https://raw.githubusercontent.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/pr-$PR_NUMBER"
    # `?v=`: a new commit of the pull request gives new URLs, so that GitHub's image cache does not show the old pictures.
    IMAGE_PATTERN='^https://raw\.githubusercontent\.com/ChenYilong/ChenYilong/master/CYLDeallocBlockExecutor/docs/assets/pr-[0-9]+/(Home|Log)-(light|dark)\.png\?v=[0-9a-f]{7}$'
    # One HTML table in one row, the name under each image, 180 px wide: the layout of CollectionViewClassifyMenu's comment.
    table='<table>'$'\n''<tr>'$'\n'
    for name in Home-light Home-dark Log-light Log-dark; do
      url="$BASE_URL/$name.png?v=${HEAD_SHA:0:7}"
      check_url "$url" "$IMAGE_PATTERN"
      table+="<td><img src=\"$url\" width=\"180\" alt=\"$name\"><br>$name</td>"$'\n'
    done
    table+='</tr>'$'\n''</table>'
    BODY+="$table"$'\n\n'
    BODY+="The image links follow \`master\` of ChenYilong/ChenYilong and are not pinned to a commit: a later run of this pull request overwrites them."$'\n'
  else
    BODY+='The images were not uploaded to the image repository; see the artifact.'$'\n'
  fi
  BODY+="Full size: [the screenshot artifact]($ARTIFACT_URL), which stops working when it expires."$'\n'
else
  BODY+='No screenshot was produced.'$'\n'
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
  echo "Updated comment $existing"
else
  gh api "repos/$GITHUB_REPOSITORY/issues/$PR_NUMBER/comments" -f body="$BODY" > /dev/null || fail "could not comment"
  echo "Created the comment"
fi
