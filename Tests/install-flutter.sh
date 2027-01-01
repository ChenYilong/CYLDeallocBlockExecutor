#!/usr/bin/env bash
# Installs the Flutter of lint/profile.json on a CI runner (Linux x86_64 or macOS arm64): the official stable archive, checked
# against the SHA-256 that releases_<os>.json publishes for it (flutterLinuxSha256, flutterMacosArm64Sha256) before anything
# is unpacked. Under GitHub Actions the SDK's bin folder is added to GITHUB_PATH.
# To move to another version, change flutterVersion, flutterRevision (the `hash`) and both digests (the `sha256`) from
# https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json and releases_macos.json
# Usage: bash Tests/install-flutter.sh <folder>
set -euo pipefail
target=${1:?usage: $0 folder}
root="$(cd "$(dirname "$0")/.." && pwd)"
platform="$(uname -s)-$(uname -m)"
case "$platform" in
  Linux-x86_64) key=flutterLinuxSha256 ;;
  Darwin-arm64) key=flutterMacosArm64Sha256 ;;
  *) echo "error: no pinned Flutter for $platform" >&2; exit 2 ;;
esac
read -r version sha < <(node -e 'const s = require(process.argv[1]).languages.dart.settings; console.log(s.flutterVersion, s[process.argv[2]])' "$root/lint/profile.json" "$key")
case "$platform" in
  Linux-x86_64) path="linux/flutter_linux_$version-stable.tar.xz" ;;
  *) path="macos/flutter_macos_arm64_$version-stable.zip" ;;
esac
mkdir -p "$target"
[[ ! -e "$target/flutter" ]] || { echo "error: $target/flutter exists" >&2; exit 2; }
archive="$target/${path##*/}"
trap 'rm -f "$archive"' EXIT
curl -fsSL --proto '=https' --proto-redir '=https' --retry 4 --retry-all-errors --connect-timeout 10 -o "$archive" \
  "https://storage.googleapis.com/flutter_infra_release/releases/stable/$path"
got=$(shasum -a 256 "$archive" | cut -d ' ' -f 1)
[[ "$got" == "$sha" ]] || { echo "error: ${archive##*/} has SHA-256 $got, expected $sha" >&2; exit 1; }
case "$archive" in
  *.zip) unzip -q "$archive" -d "$target" ;;
  *) tar -xJf "$archive" -C "$target" ;;
esac
[[ -x "$target/flutter/bin/flutter" ]] || { echo "error: the archive holds no flutter/bin/flutter" >&2; exit 1; }
[[ -z "${GITHUB_PATH:-}" ]] || echo "$(cd "$target" && pwd)/flutter/bin" >> "$GITHUB_PATH"
