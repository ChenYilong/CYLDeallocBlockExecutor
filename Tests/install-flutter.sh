#!/usr/bin/env bash
# Installs the Flutter of lint/profile.json on a Linux runner: the official stable archive, checked against the SHA-256 that
# releases_linux.json publishes for it (flutterLinuxSha256) before anything is unpacked. Under GitHub Actions the SDK's
# bin folder is added to GITHUB_PATH.
# To move to another version, change flutterVersion, flutterRevision (the `hash`) and flutterLinuxSha256 (the `sha256`) from
# https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json
# Usage: bash Tests/install-flutter.sh <folder>
set -euo pipefail
target=${1:?usage: $0 folder}
root="$(cd "$(dirname "$0")/.." && pwd)"
read -r version sha < <(node -e 'const s = require(process.argv[1]).languages.dart.settings; console.log(s.flutterVersion, s.flutterLinuxSha256)' "$root/lint/profile.json")
mkdir -p "$target"
[[ ! -e "$target/flutter" ]] || { echo "error: $target/flutter exists" >&2; exit 2; }
archive="$target/flutter_linux_$version-stable.tar.xz"
trap 'rm -f "$archive"' EXIT
curl -fsSL --proto '=https' --proto-redir '=https' --retry 4 --retry-all-errors --connect-timeout 10 -o "$archive" \
  "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/${archive##*/}"
got=$(shasum -a 256 "$archive" | cut -d ' ' -f 1)
[[ "$got" == "$sha" ]] || { echo "error: ${archive##*/} has SHA-256 $got, expected $sha" >&2; exit 1; }
tar -xJf "$archive" -C "$target"
[[ -x "$target/flutter/bin/flutter" ]] || { echo "error: the archive holds no flutter/bin/flutter" >&2; exit 1; }
[[ -z "${GITHUB_PATH:-}" ]] || echo "$(cd "$target" && pwd)/flutter/bin" >> "$GITHUB_PATH"
