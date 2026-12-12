#!/bin/bash
# Fails when a tracked file under docs/ is an image or a video. Screenshots and other attachments belong to the image
# repository (the `assets` tag of AGENTS.md), so that this repository stays small for Swift Package Manager consumers.
# Run it from any folder: ./Tests/check-no-docs-images.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FOUND="$(git -C "$ROOT" ls-files -- docs | grep -i -E '\.(png|jpe?g|gif|webp|heic|bmp|tiff?|svg|mp4|mov|m4v|webm)$' || true)"
if [[ -n "$FOUND" ]]; then
  echo "Images or videos under docs/ (move them to the image repository, see AGENTS.md, tag assets):" >&2
  echo "$FOUND" >&2
  exit 1
fi
echo "No image or video under docs/: OK"
