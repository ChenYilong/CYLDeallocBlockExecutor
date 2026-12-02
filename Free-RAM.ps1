# Windows entry point: free RAM before emulator debugging. Dry run by default; pass -Yes to act.
# All options are passed on to scripts\free-ram\free-ram-windows.ps1. See docs/Free-RAM.md.
# This file stays plain ASCII for Windows PowerShell 5.1.
& (Join-Path $PSScriptRoot 'scripts\free-ram\free-ram-windows.ps1') @args
