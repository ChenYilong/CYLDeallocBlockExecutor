#!/usr/bin/env bash
# Full CodeGraph rebuild for the root and every platform subfolder.
#
# Root: codegraph index (full rebuild from scratch).
# Platform subfolders (Android, Flutter, HarmonyOS, MiniProgram, ReactNative, Example):
#   first run  -> codegraph init -y --local-only <dir>  (creates <dir>/.codegraph, git-ignored by itself)
#   later runs -> codegraph index -q <dir>             (full rebuild of that subfolder)
# Ends with one status line per folder (files, nodes, edges).
#
# Usage: bash scripts/codegraph-rebuild.sh
# Written 2026-12-27 by macOS/CYLDeallocBlockExecutor iOS to record the rebuild done that day.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! command -v codegraph >/dev/null 2>&1; then
  echo "codegraph not found on PATH" >&2
  exit 127
fi

SUBS=(Android Flutter HarmonyOS MiniProgram ReactNative Example)

echo "== root: full rebuild"
codegraph index -q .

for d in "${SUBS[@]}"; do
  if [ -d "$d/.codegraph" ]; then
    echo "== $d: full rebuild"
    codegraph index -q "$d"
  else
    echo "== $d: init with --local-only"
    codegraph init -y --local-only "$d"
  fi
done

echo "== status"
for d in . "${SUBS[@]}"; do
  printf '%-12s ' "$d"
  codegraph status "$d" | grep -E '^\s+(Files|Nodes|Edges):' | tr -s ' ' | tr '\n' ' '
  echo
done
