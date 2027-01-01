#!/usr/bin/env bash
# Every relative link of a Markdown file points at a file. Default: the task log, docs/Lifecycle-Callbacks.md.
# It runs in the job shellcheck (through test-local-ci-scripts.sh) and, for a documents-only head, in the job changes.
# Exit 0: no broken link; 1: broken links (listed); 2: the file cannot be read.
# Usage: bash Tests/check-doc-links.sh [file]
set -uo pipefail
file="${1:-$(cd "$(dirname "$0")/.." && pwd)/docs/Lifecycle-Callbacks.md}"
[[ -r "$file" ]] || { echo "error: cannot read $file" >&2; exit 2; }
dir=$(dirname "$file")
broken="$(grep -o '](\([^)#: ]*\)[^) ]*)' "$file" | sed 's/^](//; s/)$//; s/#.*//' | grep -v -e '://' -e '^$' -e '^mailto:' \
  | while read -r link; do [[ -e "$dir/$link" ]] || echo "$link"; done)"
[[ -z "$broken" ]] || { printf 'error: broken links in %s:\n%s\n' "$file" "$broken" >&2; exit 1; }
