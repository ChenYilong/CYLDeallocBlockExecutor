#!/bin/bash
# macOS entry point: free RAM before simulator debugging. Dry run by default; pass --yes to act.
# All options are passed on to scripts/free-ram/free-ram-macos.sh (see --help). See docs/Free-RAM.md.
# Windows: Free-RAM.ps1.
exec bash "$(cd "$(dirname "$0")" && pwd)/scripts/free-ram/free-ram-macos.sh" "$@"
