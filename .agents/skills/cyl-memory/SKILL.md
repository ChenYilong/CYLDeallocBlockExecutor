---
name: cyl-memory
description: "Checklist before any claude-mem memory operation in CYLDeallocBlockExecutor (worker start, restart or diagnosis, claude-mem settings, cloud sync, watch roots, learn-codebase, memory records or notes): read the memory tag files in full, run the default check scripts/check-claude-mem.py, fix a non-ASCII device name without touching the device ID, and keep host names, device names, IDs, paths, ports and tokens out of this public repository."
---

# claude-mem memory operations (owner, 2026-12-09)

The full rules are in `docs/instructions/memory.md`. When they disagree, that file wins; fix this one.

1. Read in full: the `memory` section of `AGENTS.md`, `docs/instructions/memory.md` and `docs/learn-codebase/README.md`. Then start.
2. Run the default check: `python3 -I scripts/check-claude-mem.py` (Windows: `py -3 -I scripts\check-claude-mem.py`). It is read-only.
3. A FAIL on "device name" (cloud sync error `Header 'X-Device-Name' has invalid value`): back up `settings.json`, change only `CLAUDE_MEM_CLOUD_SYNC_DEVICE_NAME` to printable ASCII, restart the worker, check again (`memory.md`, section 4).
4. Never change, delete or print `CLAUDE_MEM_CLOUD_SYNC_DEVICE_ID`: a new ID strands the queued operations (claude-mem issue #3964).
5. "Worker unreachable" from a hook: run the check first; restart only if the worker does not answer, and tell the other sessions first, because they share the worker (`memory.md`, section 3).
6. Never print, commit or paste `settings.json` or its backups: they hold the sync token.
7. Public repository: no host name, device name, device ID, local path, port or token in any file, task log or commit. Scan staged changes with the patterns of `docs/learn-codebase/README.md`, 4.2 and 4.3.
8. After a claude-mem update or reinstall, run the check again: the host name can come back as the device name.
