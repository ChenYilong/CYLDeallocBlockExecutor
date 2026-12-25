#!/bin/sh
# Release script of CYLDeallocBlockExecutor, adapted from scripts/pod-lint.sh of CYLTabBarController.
# Usage:
#   scripts/release.sh spm <tag>            # the SwiftPM check of <tag>: manifest, then Debug and Release for simulator and device
#   scripts/release.sh verify-spm <tag>     # cold consumers with `exact: <tag>`, main repository and mirror
#   scripts/release.sh version              # print s.version
#   scripts/release.sh check-tag <tag>      # exit 1 unless <tag> equals s.version and exists on origin
#   scripts/release.sh bump <x.y.z>         # set s.version, the SPM `from:` versions in README.md, docs/*.md and the skills, the plugin
#                                           # version, the framework's MARKETING_VERSION (Carthage) and the HarmonyOS package version
#   scripts/release.sh github-release <tag> # GitHub Release with generated notes (once per tag)
#   RELEASE_REF=<tag> scripts/release.sh xcframework  # (RELEASE_REF defaults to HEAD) build build/CYLDeallocBlockExecutor.xcframework.zip (Carthage binary, optional)
#   scripts/release.sh mirror <tag>         # sync the SwiftPM source mirror CYLDeallocBlockExecutor-Swift and tag it
#   scripts/release.sh tag <x.y.z> [commit] # tag the main repository AND the mirror (commit: origin/master); also repairs a missing mirror tag
#   scripts/release.sh check-tags <tag>     # exit 1 unless the main repository and the mirror both have <tag>, for the same source commit
#   scripts/release.sh publish <tag>        # check-tag, spm, github-release, xcframework upload, mirror, verify-spm (what the Release workflow runs)
#
# Release flow: `bump` on a branch from master -> pull request, CI -> merge -> `tag <version>` (both repositories get the
# annotated tag in one run) -> the Release workflow (or `publish <tag>` by hand) runs.
# Carthage and Swift Package Manager have no registry: the git tag is the release. Carthage builds this repository
# from source (`carthage build --no-skip-current`, job `carthage` of ci.yml), so no binary spec is needed.
# Nothing here merges, tags or rewrites history; the owner decides those.
# Since 2026-12-06 (owner): `tag` creates tags, in both repositories, and is run only on the owner's order. A published tag is
# never moved or deleted.
set -e
# Git that xcodebuild and Carthage run for package resolution uses HTTP/1.1 (tag `git`).
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.version GIT_CONFIG_VALUE_0=HTTP/1.1
cd "$(dirname "$0")/.."

PODSPEC=CYLDeallocBlockExecutor.podspec
SPM_URL='https://github.com/ChenYilong/CYLDeallocBlockExecutor.git'
ASSET=CYLDeallocBlockExecutor.xcframework.zip
REPOSITORY=ChenYilong/CYLDeallocBlockExecutor
MIRROR_URL="${CYL_SWIFT_MIRROR_URL:-https://github.com/$REPOSITORY-Swift.git}"

pod_version() {
  sed -n 's/^[[:space:]]*s\.version[[:space:]]*=[[:space:]]*["'\'']\([^"'\'']*\)["'\''].*/\1/p' "$PODSPEC" | head -n 1
}

release_version() {
  version=$(pod_version)
  if [ -z "$version" ]; then
    echo "error: no s.version found in $PODSPEC" >&2
    exit 1
  fi
}

check_tag() {
  tag="$1"
  release_version
  if [ "$tag" != "$version" ]; then
    echo "error: the tag '$tag' does not match s.version $version in $PODSPEC. Bump it first (scripts/release.sh bump $tag), merge, then tag that commit." >&2
    exit 1
  fi
  if ! git ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null 2>&1; then
    echo "error: the tag '$tag' is not on origin: push it first (git push origin refs/tags/$tag)" >&2
    exit 1
  fi
  echo "Tag $tag matches s.version in $PODSPEC and exists on origin"
}

bump_version() {
  new_version="$1"
  if ! printf '%s' "$new_version" | grep -E -q '^[0-9]+\.[0-9]+\.[0-9]+$'; then
    echo "usage: $0 bump <x.y.z>   (e.g. $0 bump 1.4.1)" >&2
    exit 1
  fi
  release_version
  sed "1,/^[[:space:]]*s\.version[[:space:]]*=/s|^\([[:space:]]*s\.version[[:space:]]*=[[:space:]]*[\"']\)[^\"']*\([\"']\)|\1$new_version\2|" "$PODSPEC" > "$PODSPEC.tmp"
  mv "$PODSPEC.tmp" "$PODSPEC"
  if [ "$(pod_version)" != "$new_version" ]; then
    echo "error: could not set s.version in $PODSPEC" >&2
    exit 1
  fi
  echo "Podspec: s.version $version -> $new_version"
  update_spm
  update_plugin_version
  update_marketing_version
  update_harmonyos_version
  echo "Commit this change, merge it, then tag the merged commit $new_version."
}

# `from: "x.y.z"` (and a CocoaPods `:tag =>`) after this repository's URL or its mirror's URL (`<name>-Swift.git`) in
# README.md, docs/*.md and the skills (.agents/skills/*/SKILL.md) follows s.version.
update_spm() {
  release_version
  changed=0
  for file in README.md docs/*.md .agents/skills/*/SKILL.md; do
    [ -f "$file" ] || continue
    cp "$file" "$file.tmp"
    for url in "$SPM_URL" "${SPM_URL%.git}-Swift.git"; do
      url_pattern=$(printf '%s' "$url" | sed 's/[.]/\\./g')
      # Four forms: `.package(url: "<url>", from: "x")`, a table cell `` `<url>`, `from: "x"` ``, `:git => '<url>', :tag => 'x'`
      # and the Xcode row of README.md (`版本用 `from: "x"``, no URL on the match). Registry versions are never written here.
      sed -e "s|\($url_pattern\", from: \"\)[^\"]*\"|\1$version\"|g" \
        -e "s|\($url_pattern\`, \`from: \"\)[^\"]*\"|\1$version\"|g" \
        -e "s|\($url_pattern', :tag => '\)[^']*'|\1$version'|g" \
        -e "s|\(版本用 \`from: \"\)[^\"]*\"|\1$version\"|g" "$file.tmp" > "$file.tmp2"
      mv "$file.tmp2" "$file.tmp"
    done
    if cmp -s "$file" "$file.tmp"; then
      rm -f "$file.tmp"
    else
      mv "$file.tmp" "$file"
      changed=1
      echo "SPM: $file now uses from: \"$version\""
    fi
  done
  [ "$changed" = 1 ] || echo "SPM: every .package(url: \"$SPM_URL\", from: ...) already uses $version"
}

# The version of the framework that Carthage builds from the tag.
update_marketing_version() {
  set_version_line CYLDeallocBlockExecutor.xcodeproj/project.pbxproj 'MARKETING_VERSION = ' 's|\(MARKETING_VERSION = \)[^;]*;|\1'"$new_version"';|'
}

# The version of the HAR, which is built and published by hand (scripts/publish-platforms.sh harmonyos).
update_harmonyos_version() {
  set_version_line HarmonyOS/cyldeallocblockexecutor/oh-package.json5 '"version": ' 's|^\([[:space:]]*"version": "\)[^"]*"|\1'"$new_version"'"|'
  # The example app's lock file names the package too; `ohpm install` would otherwise rewrite it in the checkout. Only the
  # version of this package: another package in the file keeps its own.
  set_version_line HarmonyOS/entry/oh-package-lock.json5 '"name": "cyl-dealloc-block-executor"' \
    '/"name": "cyl-dealloc-block-executor"/,/"version": /s|^\([[:space:]]*"version": "\)[^"]*"|\1'"$new_version"'"|'
}

# Applies the sed script $3 to the file $1, which must have a line with $2.
set_version_line() {
  file="$1"
  [ -f "$file" ] || return 0
  grep -q "$2" "$file" || { echo "error: no '$2' line in $file" >&2; exit 1; }
  cp "$file" "$file.tmp" # keeps the file mode (project.pbxproj is tracked as 100755)
  sed "$3" "$file" > "$file.tmp"
  mv "$file.tmp" "$file"
  echo "$file: $new_version"
}

# The plugin version follows s.version: Claude Code caches a plugin by its version, so `claude plugin update` after a new
# tag finds nothing to update while the version stays the same.
update_plugin_version() {
  manifest=".claude-plugin/plugin.json"
  [ -f "$manifest" ] || return 0
  release_version
  sed "1,/\"version\"/s|\(\"version\"[[:space:]]*:[[:space:]]*\"\)[^\"]*\"|\1$version\"|" "$manifest" > "$manifest.tmp"
  if cmp -s "$manifest" "$manifest.tmp"; then rm -f "$manifest.tmp"; else mv "$manifest.tmp" "$manifest"; echo "Plugin: $manifest now has version $version"; fi
}

build_xcframework() {
  command -v carthage >/dev/null 2>&1 || { echo "error: carthage is not installed (brew install carthage)" >&2; exit 1; }
  root=$PWD
  work=$(mktemp -d "${TMPDIR:-/tmp}/cyl-xcframework.XXXXXX")
  git archive "${RELEASE_REF:-HEAD}" | tar -x -C "$work"
  (cd "$work" && carthage build --no-skip-current --use-xcframeworks --platform iOS)
  mkdir -p "$root/build"
  rm -f "$root/build/$ASSET"
  (cd "$work/Carthage/Build" && zip -qry "$root/build/$ASSET" CYLDeallocBlockExecutor.xcframework)
  rm -rf "$work"
  echo "Carthage: build/$ASSET"
}

# Builds only the package: xcodebuild would pick the .xcodeproj over Package.swift in the same folder.
build_package() {
  ref="${1:?usage: $0 spm <tag>}"
  work=$(mktemp -d "${TMPDIR:-/tmp}/cyl-spm.XXXXXX")
  git archive "$ref" Package.swift CYLDeallocBlockExecutor | tar -x -C "$work"
  (cd "$work" && swift package describe >/dev/null)
  for configuration in Debug Release; do
    for destination in 'generic/platform=iOS Simulator' 'generic/platform=iOS'; do
      (cd "$work" && xcodebuild build -scheme CYLDeallocBlockExecutor -configuration "$configuration" -destination "$destination" \
        -derivedDataPath "$work/dd" CODE_SIGNING_ALLOWED=NO -quiet)
      echo "SwiftPM: $configuration, $destination: OK"
    done
  done
  rm -rf "$work"
  echo "SwiftPM: the package of $ref builds"
}

verify_spm() {
  tag="${1:?usage: $0 verify-spm <tag>}"
  for url in "$SPM_URL" "https://github.com/$REPOSITORY-Swift.git"; do
    name=$(basename "$url" .git)
    work=$(mktemp -d "${TMPDIR:-/tmp}/cyl-verify.XXXXXX")
    mkdir -p "$work/Sources/Consumer"
    cat > "$work/Package.swift" <<EOF
// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Consumer", platforms: [.iOS(.v15)], products: [.library(name: "Consumer", targets: ["Consumer"])],
  dependencies: [.package(url: "$url", exact: "$tag")],
  targets: [.target(name: "Consumer", dependencies: [.product(name: "CYLDeallocBlockExecutor", package: "$name")])])
EOF
    echo 'import CYLDeallocBlockExecutor' > "$work/Sources/Consumer/Consumer.swift"
    (cd "$work" && xcodebuild build -scheme Consumer -destination 'generic/platform=iOS Simulator' -derivedDataPath "$work/dd" \
      -clonedSourcePackagesDirPath "$work/spm" -packageCachePath "$work/cache" -quiet)
    rm -rf "$work"
    echo "SwiftPM: a cold consumer builds with $url exact $tag"
  done
}

github_release() {
  tag="${1:?usage: $0 github-release <tag>}"
  if gh release view "$tag" --repo "$REPOSITORY" >/dev/null 2>&1; then
    echo "Release $tag already exists."
  else
    gh release create "$tag" --repo "$REPOSITORY" --verify-tag --generate-notes --title "$tag"
  fi
}

# The commit a remote tag points at (the peeled commit of an annotated tag); empty when the remote has no such tag.
remote_tag_commit() {
  refs=$(git ls-remote --tags "$1" "refs/tags/$2" "refs/tags/$2^{}") || { echo "error: cannot read the tags of $1" >&2; exit 1; }
  printf '%s\n' "$refs" | awk '/\^\{\}$/ { peeled = $1 } !/\^\{\}$/ { plain = $1 } END { print (peeled != "" ? peeled : plain) }'
}

# Both repositories have <tag>, and the mirror's tag message names the source commit of the main repository's tag.
check_tags() {
  tag="${1:?usage: $0 check-tags <tag>}"
  main_commit=$(remote_tag_commit origin "$tag")
  mirror_commit=$(remote_tag_commit "$MIRROR_URL" "$tag")
  echo "main repository: ${main_commit:-no tag $tag}"
  echo "mirror:          ${mirror_commit:-no tag $tag}"
  [ -n "$main_commit" ] && [ -n "$mirror_commit" ] || return 1
  work=$(mktemp -d "${TMPDIR:-/tmp}/cyl-tags.XXXXXX")
  git init -q --bare "$work"
  git -C "$work" fetch -q --depth 1 "$MIRROR_URL" "refs/tags/$tag:refs/tags/$tag"
  message=$(git -C "$work" tag -l --format='%(contents)' "$tag")
  rm -rf "$work"
  case "$message" in
    *"$main_commit"*) echo "Tag $tag is in both repositories, for source commit $main_commit" ;;
    *) echo "error: the mirror's tag $tag was not made from $main_commit: $message" >&2; return 1 ;;
  esac
}

# Git with the credentials scripts/sync-swift-mirror.sh uses for the mirror (`gh auth git-credential` when gh exists), so the
# write check below fails exactly when the sync would.
mirror_git() {
  if command -v gh > /dev/null 2>&1; then
    git -c credential.helper= -c "credential.helper=!gh auth git-credential" "$@"
  else
    git "$@"
  fi
}

# Tags the main repository and the mirror. Everything that can be checked is checked before the first push; a side that
# already has the tag is skipped, so the same command repairs a release whose mirror tag is missing.
tag_release() {
  tag="${1:?usage: $0 tag <x.y.z> [commit]}"
  printf '%s' "$tag" | grep -E -q '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "error: '$tag' is not x.y.z" >&2; exit 1; }
  git fetch -q origin master
  existing=$(remote_tag_commit origin "$tag")
  commit=$(git rev-parse --verify "${2:-${existing:-origin/master}}^{commit}")
  if [ -n "$existing" ] && [ "$existing" != "$commit" ]; then
    echo "error: origin already has tag $tag on $existing, not on $commit. A published tag is never moved." >&2
    exit 1
  fi
  at_commit=$(git show "$commit:$PODSPEC" | sed -n 's/^[[:space:]]*s\.version[[:space:]]*=[[:space:]]*["'\'']\([^"'\'']*\)["'\''].*/\1/p' | head -n 1)
  [ "$at_commit" = "$tag" ] || { echo "error: s.version at $commit is '$at_commit', not $tag (scripts/release.sh bump $tag, merge, then tag)" >&2; exit 1; }
  git merge-base --is-ancestor "$commit" origin/master || { echo "error: $commit is not on origin/master" >&2; exit 1; }
  if [ -z "$existing" ]; then
    mirror_git push -q --dry-run "$MIRROR_URL" "$commit:refs/tags/cyl-write-check" || { echo "error: no push access to $MIRROR_URL; nothing was tagged" >&2; exit 1; }
    build_package "$commit"
    git tag -a "$tag" -m "CYLDeallocBlockExecutor $tag" "$commit" 2>/dev/null || [ "$(git rev-parse "$tag^{commit}")" = "$commit" ] ||
      { echo "error: a local tag $tag points at another commit; nothing was pushed" >&2; exit 1; }
    git push -q origin "refs/tags/$tag"
    echo "Tagged the main repository: $tag at $commit"
  else
    echo "The main repository already has $tag at $commit"
  fi
  if ! bash scripts/sync-swift-mirror.sh "$tag" || ! check_tags "$tag"; then
    echo "error: $tag is NOT in both repositories. Fix the cause, then run: sh scripts/release.sh tag $tag" >&2
    exit 1
  fi
}

case "$1" in
  version)        release_version; echo "$version" ;;
  check-tag)      check_tag "${2:?usage: $0 check-tag <tag>}" ;;
  bump)           bump_version "${2:-}" ;;
  github-release) github_release "${2:-}" ;;
  xcframework)    build_xcframework ;;
  tag)            tag_release "${2:-}" "${3:-}" ;;
  check-tags)     check_tags "${2:-}" ;;
  mirror)         bash scripts/sync-swift-mirror.sh "${2:?usage: $0 mirror <tag>}" ;;
  spm)            build_package "${2:-}" ;;
  verify-spm)     verify_spm "${2:-}" ;;
  publish)        tag="${2:?usage: $0 publish <tag>}"
                  check_tag "$tag"
                  build_package "$tag"
                  github_release "$tag"
                  RELEASE_REF="$tag" build_xcframework
                  gh release upload "$tag" "build/$ASSET" --repo "$REPOSITORY" --clobber
                  bash scripts/sync-swift-mirror.sh "$tag"
                  check_tags "$tag"
                  verify_spm "$tag" ;;
  *)              echo "usage: $0 {version|tag <x.y.z> [commit]|check-tags <tag>|check-tag <tag>|bump <x.y.z>|spm <tag>|verify-spm <tag>|github-release <tag>|xcframework|mirror <tag>|publish <tag>}" >&2; exit 1 ;;
esac
