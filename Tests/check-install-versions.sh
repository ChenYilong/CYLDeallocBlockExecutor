#!/usr/bin/env bash
# Every install instruction in the Markdown files of <folder> names <version>. Prints "<file>:<line>: <kind> <version>" for
# each one that does not, and exits 1. A folder with no install instruction at all is an error: the patterns are then out of
# date. The changelog, the task log and the dated notes are history, not instructions.
# With CYL_ANNOTATE set, each one is also a GitHub annotation.
# Usage: bash Tests/check-install-versions.sh <folder> <version>
set -uo pipefail
dir=${1:?usage: $0 <folder> <version>}
expected=${2:?usage: $0 <folder> <version>}
cd "$dir" || exit 2

v='[0-9]+\.[0-9]+\.[0-9]+'
# kind, then an extended regular expression whose match ends with the version.
patterns=(
  "spm-url" "github\.com/ChenYilong/CYLDeallocBlockExecutor(-Swift)?\.git(\", from: \"|\`, \`from: \"|', :tag => ')$v"
  "xcode-row" "版本用 \`from: \"$v"
  "maven" "io\.github\.chenyilong:cyl-dealloc-block-executor-(core|android):$v"
  "pub" "cyl_dealloc_block_executor: \^$v"
  "npm" "cyl-dealloc-block-executor(-react-native|-miniprogram)?(@|\": \"\^)$v"
  "skill-header" "of this library, master, $v"
)

files=()
while IFS= read -r file; do
  case "$file" in
    CHANGELOG.md | docs/Lifecycle-Callbacks.md | docs/todo/* | docs/instructions/learn-codebase/* | lint/* | */._* | ._*) ;;
    *) [[ -f "$file" ]] && files+=("$file") ;;
  esac
done < <({ git ls-files -co --exclude-standard -- '*.md' 2>/dev/null || find . -name '*.md' | sed 's|^\./||'; } | sort)
[[ ${#files[@]} -gt 0 ]] || { echo "error: no Markdown file in $dir" >&2; exit 2; }

found=0
stale=0
for ((i = 0; i < ${#patterns[@]}; i += 2)); do
  while IFS= read -r hit; do
    [[ -n "$hit" ]] || continue
    found=$((found + 1))
    version=$(grep -oE "$v\$" <<<"$hit")
    [[ "$version" == "$expected" ]] && continue
    stale=$((stale + 1))
    where=$(cut -d : -f 1-2 <<<"$hit")
    echo "$where: ${patterns[i]} $version"
    [[ -z "${CYL_ANNOTATE:-}" ]] ||
      echo "::error file=${where%:*},line=${where##*:}::install instruction names $version, not $expected (docs/Release.md)" >&2
  done < <(grep -HnoE -- "${patterns[i + 1]}" "${files[@]}")
done
[[ $found -gt 0 ]] || { echo "error: no install instruction found in $dir: the patterns are out of date" >&2; exit 2; }
[[ $stale -eq 0 ]]
