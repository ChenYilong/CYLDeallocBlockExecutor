#!/usr/bin/env bash
# Prints the path of a pinned lint tool, downloading it on first use. The download is checked against the SHA-256 that the
# GitHub release of the tool publishes for the asset (detekt: the digest Maven Central publishes), and the binary, cached or
# new, against its own SHA-256 (`bin`, taken from the checked asset) on every run. eslint, yamllint, ruff and clang-tidy come from
# lint/eslint/package-lock.json and lint/requirements/*.txt: npm and pip check the digest of every file they install.
# Usage: bash Tests/lint-tool.sh {ast-grep|shellcheck|swiftlint|actionlint|detekt|pwsh|psscriptanalyzer|eslint|yamllint|ruff|clang-tidy}
# Cache: CYL_LINT_CACHE, default ~/.cache/cyl-lint.
# To move to another version, change the version and the digests (`bin`: shasum -a 256 of the unpacked binary): gh api repos/<owner>/<repo>/releases/tags/<tag> \
#   --jq '.assets[] | "\(.name) \(.digest)"'
set -euo pipefail

names='ast-grep|shellcheck|swiftlint|actionlint|detekt|pwsh|psscriptanalyzer|eslint|yamllint|ruff|clang-tidy'
tool=${1:?usage: $0 tool}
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
  swiftlint)
    version=0.65.1
    case "$platform" in
      Darwin-*) asset=portable_swiftlint.zip sha=c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0
        binary=swiftlint bin=52112ece2dfa99c2442a1367f9a365d43784714cf224c3675bf8bc2f18ebd7c8 ;;
      *) echo "error: no pinned swiftlint for $platform" >&2; exit 2 ;;
    esac
    url="https://github.com/realm/SwiftLint/releases/download/$version/$asset" ;;
  actionlint)
    version=1.7.12
    case "$platform" in
      Darwin-arm64) asset=actionlint_${version}_darwin_arm64.tar.gz sha=aba9ced2dee8d27fecca3dc7feb1a7f9a52caefa1eb46f3271ea66b6e0e6953f
        bin=8db11704dc296f096216db4db65d86cd7f0ebfdf4c38453a1da276b137b88388 ;;
      Linux-x86_64) asset=actionlint_${version}_linux_amd64.tar.gz sha=8aca8db96f1b94770f1b0d72b6dddcb1ebb8123cb3712530b08cc387b349a3d8
        bin=c872d6db8c6bf83a8eaa704fc93999f027d55dffbc63b8a6abdccb47df5f4cd4 ;;
      *) echo "error: no pinned actionlint for $platform" >&2; exit 2 ;;
    esac
    url="https://github.com/rhysd/actionlint/releases/download/v$version/$asset"
    binary=actionlint ;;
  detekt)
    version=1.23.8
    asset=detekt-cli-$version-all.jar sha=3afe89a11120303c73c9bdda3d8fe558dd9070a6937d27819ddc04b275381245
    url="https://repo1.maven.org/maven2/io/gitlab/arturbosch/detekt/detekt-cli/$version/$asset"
    binary=$asset bin=$sha ;;
  pwsh)
    version=7.5.4
    case "$platform" in
      Darwin-arm64) asset=powershell-$version-osx-arm64.tar.gz sha=3aaadd7ca62f1e4dbe59145b6af24e926d61f8da8a4782bc535e500c184135f0
        bin=102599d3affcfd3d296fc7e6ed733c7ff5dcd315fdff8118c69a111c90109d8b ;;
      Linux-x86_64) asset=powershell-$version-linux-x64.tar.gz sha=1fd7983fe56ca9e6233f126925edb24bf6b6b33e356b69996d925c4db94e2fef
        bin=e0c6c82153c6655a842602be4ea7607d4e3a137b1956668ef44d1b1b7bf939b8 ;;
      *) echo "error: no pinned pwsh for $platform" >&2; exit 2 ;;
    esac
    url="https://github.com/PowerShell/PowerShell/releases/download/v$version/$asset"
    binary=pwsh ;;
  psscriptanalyzer)
    version=1.25.0
    asset=PSScriptAnalyzer.$version.nupkg sha=14e634c828eb98efb9f40b2918ba90f139ed5eccdf663a2a747736d996995d60
    url="https://github.com/PowerShell/PSScriptAnalyzer/releases/download/$version/$asset"
    binary=PSScriptAnalyzer.psd1 bin=2b219f688bcdd67101040f845e530b22907d39bbf49089b4b5b2afaba7996791 ;;
  eslint|yamllint|ruff|clang-tidy) ;;
  *) echo "usage: $0 $names" >&2; exit 2 ;;
esac

digest() {
  local file=$1
  shasum -a 256 "$file" | cut -d ' ' -f 1
}
root="${CYL_LINT_CACHE:-$HOME/.cache/cyl-lint}"
repo="$(cd "$(dirname "$0")/.." && pwd)"

# Package managers: one folder per content of the pin file, so a new pin installs anew.
install_from() { # pin files...
  cat "$@" | shasum -a 256 | cut -c 1-16
}
case "$tool" in
  eslint)
    cache="$root/eslint-$(install_from "$repo/lint/eslint/package-lock.json")"
    if [[ ! -f "$cache/.ok" ]]; then
      rm -rf "$cache"; mkdir -p "$cache"
      cp "$repo/lint/eslint/package.json" "$repo/lint/eslint/package-lock.json" "$cache/"
      (cd "$cache" && npm ci --ignore-scripts --no-audit --no-fund --silent) >&2
      touch "$cache/.ok"
    fi
    echo "$cache/node_modules"
    exit 0 ;;
  yamllint|ruff|clang-tidy)
    cache="$root/$tool-$platform-$(install_from "$repo/lint/requirements/$tool.txt")"
    if [[ ! -f "$cache/.ok" ]]; then
      rm -rf "$cache"; mkdir -p "$root"
      python3 -c 'import sys; sys.exit(sys.version_info < (3, 10))' || { echo "error: $tool needs python3 3.10 or later" >&2; exit 2; }
      python3 -m venv "$cache" >&2
      "$cache/bin/pip" install --quiet --disable-pip-version-check --require-hashes --only-binary=:all: -r "$repo/lint/requirements/$tool.txt" >&2
      touch "$cache/.ok"
    fi
    echo "$cache/bin/$tool"
    exit 0 ;;
  *) ;; # every other tool is a downloaded file: below
esac

cache="$root/$tool-$version-$platform"
if [[ ! -f "$cache/$binary" || "$(digest "$cache/$binary")" != "$bin" ]]; then
  mkdir -p "$(dirname "$cache")"
  work=$(mktemp -d "$(dirname "$cache")/download.XXXXXX")
  trap 'rm -rf "$work"' EXIT
  curl -fsSL --proto '=https' --proto-redir '=https' --retry 4 --retry-all-errors --connect-timeout 10 -o "$work/$asset" "$url"
  got=$(digest "$work/$asset")
  [[ "$got" == "$sha" ]] || { echo "error: $asset has SHA-256 $got, expected $sha" >&2; exit 2; }
  mkdir "$work/out"
  case "$asset" in
    *.zip|*.nupkg) unzip -q "$work/$asset" -d "$work/out" ;;
    *.jar) cp "$work/$asset" "$work/out/$asset" ;;
    *) tar -xzf "$work/$asset" -C "$work/out" ;;
  esac
  [[ "$tool" != pwsh ]] || chmod +x "$work/out/pwsh"
  got=$(digest "$work/out/$binary")
  [[ "$got" == "$bin" ]] || { echo "error: $binary of $asset has SHA-256 $got, expected $bin" >&2; exit 2; }
  rm -rf "$cache"
  mv "$work/out" "$cache"
fi
echo "$cache/$binary"
