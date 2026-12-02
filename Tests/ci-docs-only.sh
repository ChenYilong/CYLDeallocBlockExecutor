#!/bin/bash
# Decides whether a push changed only documents, so that CI needs no new run (owner, 2026-12-02).
#   ./Tests/ci-docs-only.sh <before commit> <head commit>
# Prints `docs_only=true` when every file changed between the two commits is a document, otherwise `docs_only=false`.
# A document is: any Markdown file, anything under docs/, and LICENSE. Workflows, scripts, sources and resources are code.
# A missing or unknown <before> (first push, force push, manual run) means `false`: CI runs.
set -euo pipefail
BEFORE="${1:-}"
HEAD_SHA="${2:-HEAD}"
if [ -z "$BEFORE" ] || [ "$BEFORE" = "0000000000000000000000000000000000000000" ] || ! git cat-file -e "$BEFORE^{commit}" 2> /dev/null; then
  echo "docs_only=false"
  exit 0
fi
CODE="$(git diff --name-only "$BEFORE" "$HEAD_SHA" | grep -v -E '(\.md$|^docs/|^LICENSE$)' || true)"
if [ -z "$CODE" ] && [ -n "$(git diff --name-only "$BEFORE" "$HEAD_SHA")" ]; then
  echo "docs_only=true"
else
  echo "docs_only=false"
fi
