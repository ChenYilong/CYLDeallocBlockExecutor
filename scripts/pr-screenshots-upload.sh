#!/bin/bash
# Usage: scripts/pr-screenshots-upload.sh <folder with the four PNGs>
# Commits the screenshots of one pull request to the image repository (the `assets` tag of AGENTS.md), in one commit, as
# CYLDeallocBlockExecutor/docs/assets/ci-pr-<number>-<name>.png, the layout of CollectionViewClassifyMenu (docs/PR-Screenshots.md).
# A run uploads only when its commit is the head of the pull request as it reads it, before its first call to the image
# repository. The head is read with PR_TOKEN (the job's token: the image token may not read this repository's pull requests).
# A superseded run makes no call to the image repository, so an older run does not replace the pictures of a newer head. A head
# that moves after that read is left to the run of the new head, which waits in the concurrency group of the comment job.
# Nothing is written to this repository. Prints `uploaded=true` and `sha=<image repository commit>`, or `uploaded=false`:
# stdout is read as step outputs, so messages go to stderr.
# Needs GH_TOKEN (contents write on the image repository; empty: skip), PR_TOKEN (reads the pull request), PR_NUMBER,
# GITHUB_REPOSITORY, HEAD_SHA (the commit of this run), GITHUB_RUN_ID, jq.
set -euo pipefail
SOURCE=${1:?usage: $0 <folder>}
REPO=ChenYilong/ChenYilong
BRANCH=master

if [[ -z "${GH_TOKEN:-}" ]]; then
  echo "No token for the image repository (the secret SWIFT_MIRROR_TOKEN is empty, as for a fork): images not uploaded" >&2
  echo "uploaded=false"
  exit 0
fi
[[ "${PR_NUMBER:-}" =~ ^[0-9]+$ ]] || { echo "error: PR_NUMBER is not a number" >&2; exit 1; }
FOLDER="CYLDeallocBlockExecutor/docs/assets"

is_sha() { [[ "$1" =~ ^[0-9a-f]{40}$ ]]; }

# Fails closed: without the commit of this run and the token that reads the head, nothing is uploaded.
is_sha "${HEAD_SHA:-}" || { echo "error: HEAD_SHA is not a commit" >&2; exit 1; }
[[ -n "${PR_TOKEN:-}" && -n "${GITHUB_REPOSITORY:-}" ]] || { echo "error: PR_TOKEN and GITHUB_REPOSITORY are needed to read the pull request head" >&2; exit 1; }
# Before any blob, tree, commit or ref call. GH_TOKEN is the image token, so the head is read with PR_TOKEN.
current=$(GH_TOKEN="$PR_TOKEN" gh api "repos/$GITHUB_REPOSITORY/pulls/$PR_NUMBER" --jq .head.sha) || current=""
is_sha "$current" || { echo "error: could not read the pull request head" >&2; exit 1; }
if [[ "$current" != "$HEAD_SHA" ]]; then
  echo "The pull request head is $current, not $HEAD_SHA: a newer run uploads the images; this run uploads nothing." >&2
  echo "uploaded=false"
  exit 0
fi

# The blobs do not depend on the branch head, so they are sent once. The image goes through stdin, not the command line.
entries='[]'
for name in Home-light Home-dark Log-light Log-dark; do
  file="$SOURCE/$name.png"
  [[ -s "$file" ]] || { echo "error: $name.png is missing or empty" >&2; exit 1; }
  blob=$(base64 < "$file" | tr -d '\r\n' | jq -Rs '{content: ., encoding: "base64"}' |
    gh api "repos/$REPO/git/blobs" --input - --jq .sha)
  is_sha "$blob" || { echo "error: no blob for $name.png" >&2; exit 1; }
  entries=$(jq -c --arg path "$FOLDER/ci-pr-$PR_NUMBER-$name.png" --arg sha "$blob" \
    '. + [{path: $path, mode: "100644", type: "blob", sha: $sha}]' <<< "$entries")
done

# Another push may move the branch between reading and updating it: start again from the new head. Never forced.
for attempt in 1 2 3 4; do
  if head=$(gh api "repos/$REPO/git/ref/heads/$BRANCH" --jq .object.sha) && is_sha "$head" &&
    base=$(gh api "repos/$REPO/git/commits/$head" --jq .tree.sha) && is_sha "$base" &&
    tree=$(jq -n --arg base "$base" --argjson tree "$entries" '{base_tree: $base, tree: $tree}' |
      gh api "repos/$REPO/git/trees" --input - --jq .sha) && is_sha "$tree"; then
    if [[ "$tree" == "$base" ]]; then
      echo "The images are unchanged: no commit" >&2
      echo "uploaded=true"
      echo "sha=$head"
      exit 0
    fi
    if commit=$(jq -n --arg message "chore: 📸 CYLDeallocBlockExecutor pull request $PR_NUMBER screenshots, run $GITHUB_RUN_ID" \
      --arg tree "$tree" --arg parent "$head" '{message: $message, tree: $tree, parents: [$parent]}' |
      gh api "repos/$REPO/git/commits" --input - --jq .sha) && is_sha "$commit" &&
      gh api -X PATCH "repos/$REPO/git/refs/heads/$BRANCH" -f sha="$commit" -F force=false > /dev/null; then
      echo "Committed $commit to $REPO" >&2
      echo "uploaded=true"
      echo "sha=$commit"
      exit 0
    fi
  fi
  echo "Attempt $attempt did not update $REPO" >&2
  [[ $attempt -lt 4 ]] && sleep $((attempt * 3))
done
echo "error: could not commit to $REPO (does the token have contents write there?)" >&2
exit 1
