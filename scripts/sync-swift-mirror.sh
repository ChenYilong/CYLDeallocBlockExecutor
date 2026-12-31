#!/bin/bash
# Usage: scripts/sync-swift-mirror.sh <tag>      e.g. scripts/sync-swift-mirror.sh 1.4.0
#
# Copies Package.swift, CYLDeallocBlockExecutor/, LICENSE, .agents/skills/ and .claude-plugin/ (the last two only when the tag has them) of a PUSHED tag of this repository into the source mirror
# ChenYilong/CYLDeallocBlockExecutor-Swift (docs/SPM-Support.md, row C1) and tags the mirror commit with the same tag. A project
# that depends on the mirror clones well under 1 MB, not this whole repository with its pull-request refs. Never forces a push; the
# tag must already be on origin, so the mirror never holds a release that the source does not. Everything in the mirror is replaced
# by the archive and its README.md is written from scripts/swift-mirror-README.md. Modelled on CYLTabBarController's
# scripts/sync-spm-mirror.sh. Git talks to GitHub over HTTP/1.1 (tag `git` of AGENTS.md).
set -euo pipefail

TAG="${1:?usage: $0 <tag>}"
MIRROR_URL="${CYL_SWIFT_MIRROR_URL:-https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift.git}"
cd "$(dirname "$0")/.."
SRC="$PWD"
GIT=(git -c http.version=HTTP/1.1)
if command -v gh > /dev/null 2>&1; then
  GIT+=(-c credential.helper= -c "credential.helper=!gh auth git-credential")
fi

# The commit comes from origin's tag, never from a local tag of the same name: the mirror's tag cannot be corrected later.
REFS="$("${GIT[@]}" ls-remote --tags origin "refs/tags/$TAG" "refs/tags/$TAG^{}")"
if [[ -z "$REFS" ]]; then
  echo "error: tag $TAG is not on origin" >&2
  exit 1
fi
# An annotated tag lists its commit on the "^{}" line, which comes last; a lightweight tag has one line.
SHA="$(printf '%s\n' "$REFS" | tail -n 1 | cut -f 1)"
if LOCAL="$(git rev-parse -q --verify "refs/tags/$TAG^{commit}")"; then
  if [[ "$LOCAL" != "$SHA" ]]; then
    echo "error: the local tag $TAG points at $LOCAL, origin's at $SHA. Delete or correct the local tag first; nothing was mirrored." >&2
    exit 1
  fi
else
  "${GIT[@]}" fetch -q origin "refs/tags/$TAG:refs/tags/$TAG"
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cyl-swift-mirror.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/archive" "$WORK/mirror"
# The agent skills and their Claude Code plugin manifests travel with the mirror (docs/instructions/learn-codebase-publish.md, sections 7 and 8). The
# script replaces everything in the mirror, so a file pushed there by hand would be deleted by the next sync. A tag that predates them has neither.
PATHS=(Package.swift CYLDeallocBlockExecutor LICENSE)
for extra in .agents/skills .claude-plugin; do
  if git cat-file -e "$SHA:$extra" 2> /dev/null; then PATHS+=("$extra"); fi
done
git archive "$SHA" "${PATHS[@]}" | tar -x -C "$WORK/archive"

if "${GIT[@]}" ls-remote --exit-code --heads "$MIRROR_URL" master > /dev/null 2>&1; then
  "${GIT[@]}" clone -q --branch master "$MIRROR_URL" "$WORK/mirror"
else
  git -C "$WORK/mirror" init -q -b master
fi
if "${GIT[@]}" -C "$WORK/mirror" ls-remote --exit-code --tags "$MIRROR_URL" "refs/tags/$TAG" > /dev/null 2>&1; then
  echo "Mirror tag $TAG already exists; nothing to do."
  exit 0
fi
rsync -a --delete --exclude '.git' "$WORK/archive/" "$WORK/mirror/"
sed -e "s|@TAG@|$TAG|g" -e "s|@SHA@|$SHA|g" "$SRC/scripts/swift-mirror-README.md" > "$WORK/mirror/README.md"
cd "$WORK/mirror"
# The identity of the mirror's commits and tags, set in the temporary clone only (a CI runner has none).
git config user.name "ChenYilong"
git config user.email "luohanchenyilong@163.com"
git add -A
if ! git diff --cached --quiet; then
  git commit -q -m "Sync from ChenYilong/CYLDeallocBlockExecutor@$SHA (tag $TAG)"
fi
git remote get-url origin > /dev/null 2>&1 || git remote add origin "$MIRROR_URL"
git tag -a "$TAG" -m "Mirror of CYLDeallocBlockExecutor $TAG ($SHA)"
# Two syncs can race (release.yml and the local `scripts/release.sh tag` both run this script). When the push fails, look at the
# mirror's tag: a message that names $SHA means a concurrent run made it, which is the result wanted here.
if ! PUSH_ERR="$("${GIT[@]}" push -q --atomic origin "HEAD:refs/heads/master" "refs/tags/$TAG" 2>&1)"; then
  REMOTE_MSG=""
  if "${GIT[@]}" fetch -q origin "refs/tags/$TAG:refs/tags/cyl-remote-check" > /dev/null 2>&1; then
    REMOTE_MSG="$(git tag -l --format='%(contents)' cyl-remote-check)"
  fi
  case "$REMOTE_MSG" in
    *"$SHA"*) echo "Mirror tag $TAG was made by a concurrent run (source $SHA); continuing." ;;
    *) printf '%s\n' "$PUSH_ERR" >&2; echo "error: the push to the mirror failed" >&2; exit 1 ;;
  esac
fi
# A GitHub Release only for a GitHub mirror (a test mirror is a local repository).
if [[ "$MIRROR_URL" == https://github.com/* ]] && command -v gh > /dev/null 2>&1 && ! gh release view "$TAG" --repo "${MIRROR_URL%.git}" > /dev/null 2>&1; then
  gh release create "$TAG" --repo "${MIRROR_URL%.git}" --verify-tag --title "$TAG" \
    --notes "Source mirror of CYLDeallocBlockExecutor $TAG ($SHA). Notes: https://github.com/ChenYilong/CYLDeallocBlockExecutor/releases/tag/$TAG"
fi
echo "Mirror master is at $(git rev-parse --short HEAD) with tag $TAG (source $SHA)."
