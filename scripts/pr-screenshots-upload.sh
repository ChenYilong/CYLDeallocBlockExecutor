#!/bin/bash
# Usage: scripts/pr-screenshots-upload.sh <folder with the four PNGs>
# Commits the screenshots of one pull request to the image repository (the `assets` tag of AGENTS.md), in one commit, as
# CYLDeallocBlockExecutor/docs/assets/ci-pr-<number>-<name>.png, the layout of CollectionViewClassifyMenu (docs/PR-Screenshots.md).
# Nothing is written to this repository. Prints `uploaded=true` and `sha=<image repository commit>`, or `uploaded=false`:
# stdout is read as step outputs, so messages go to stderr.
# Needs GH_TOKEN (contents write on the image repository; empty: skip), PR_NUMBER, GITHUB_RUN_ID, jq.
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
