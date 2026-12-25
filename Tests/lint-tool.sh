#!/usr/bin/env bash
# Prints the path of a pinned lint tool, downloading it on first use. The download is checked against the SHA-256 that the
# GitHub release of the tool publishes for the asset, and the binary, cached or new, against its own SHA-256 (`bin`, taken
# from the checked asset) on every run. Usage: bash Tests/lint-tool.sh {ast-grep|shellcheck}
# Cache: CYL_LINT_CACHE, default ~/.cache/cyl-lint.
# To move to another version, change the version and the digests (`bin`: shasum -a 256 of the unpacked binary): gh api repos/<owner>/<repo>/releases/tags/<tag> \
#   --jq '.assets[] | "\(.name) \(.digest)"'
set -euo pipefail

tool=${1:?usage: $0 ast-grep|shellcheck}
platform="$(uname -s)-$(uname -m)"
case "$tool" in
  ast-grep)
    version=0.51.4
    case "$platform" in
      Darwin-arm64) asset=app-aarch64-apple-darwin.zip sha=84f40ecf1732d4c3adf62a1a5e4b4d02f825f05cf82acdfcd71a85e7100fea2c
        bin=273448fb8a2e3d1df8c41e91be5906ae3613b57fb4eaf010cd387c2c7935cf56 ;;
      Linux-x86_64) asset=app-x86_64-unknown-linux-gnu.zip sha=d45e3e09868fe7feda84a8d3ea507529c651b5a251e4a39b628a4030180b02e1
        bin=5ceda19837666c23f196d802402e17d13ce5b1bc9af3a9fb0d6e5cb8f96568b4 ;;
      *) echo "error: no pinned ast-grep for $platform" >&2; exit 2 ;;
    esac
    url="https://github.com/ast-grep/ast-grep/releases/download/$version/$asset"
    binary=ast-grep ;;
  shellcheck)
    version=0.12.0
    case "$platform" in
      Darwin-arm64) asset=shellcheck-v$version.darwin.aarch64.tar.gz sha=c014f7e5f766d68c9ce6f2cd322f8c2b7e531dc7ad7f008b30ec76b6d606a307
        bin=ef0bab89fa35e41211ebbca73777ccfec91031cd117dab0b3749d0bef922d034 ;;
      Linux-x86_64) asset=shellcheck-v$version.linux.x86_64.tar.gz sha=11b3672390576d2dc9d7172d52d51a90f917100b07e0f840a1a96bcc6bc9294e
        bin=2e1c33d3178d2638978618a20bdb9d0dc099899d2570d91a6f5cc37224aece46 ;;
      *) echo "error: no pinned shellcheck for $platform" >&2; exit 2 ;;
    esac
    url="https://github.com/koalaman/shellcheck/releases/download/v$version/$asset"
    binary=shellcheck-v$version/shellcheck ;;
  *) echo "usage: $0 ast-grep|shellcheck" >&2; exit 2 ;;
esac

cache="${CYL_LINT_CACHE:-$HOME/.cache/cyl-lint}/$tool-$version-$platform"
digest() {
  local file=$1
  shasum -a 256 "$file" | cut -d ' ' -f 1
}
if [[ ! -x "$cache/$binary" || "$(digest "$cache/$binary")" != "$bin" ]]; then
  mkdir -p "$(dirname "$cache")"
  work=$(mktemp -d "$(dirname "$cache")/download.XXXXXX")
  trap 'rm -rf "$work"' EXIT
  curl -fsSL --proto '=https' --proto-redir '=https' --retry 4 --retry-all-errors --connect-timeout 10 -o "$work/$asset" "$url"
  got=$(digest "$work/$asset")
  [[ "$got" == "$sha" ]] || { echo "error: $asset has SHA-256 $got, expected $sha" >&2; exit 2; }
  mkdir "$work/out"
  case "$asset" in
    *.zip) unzip -q "$work/$asset" -d "$work/out" ;;
    *) tar -xzf "$work/$asset" -C "$work/out" ;;
  esac
  got=$(digest "$work/out/$binary")
  [[ "$got" == "$bin" ]] || { echo "error: $binary of $asset has SHA-256 $got, expected $bin" >&2; exit 2; }
  rm -rf "$cache"
  mv "$work/out" "$cache"
fi
echo "$cache/$binary"
