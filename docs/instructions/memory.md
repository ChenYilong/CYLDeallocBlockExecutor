# Memory: claude-mem rules, default check and fix records

Tag: `memory` in [`AGENTS.md`](../../AGENTS.md). Owner, 2026-12-09.

This repository is public. Nothing in this file, in the task log or in a commit may contain a host name, a device name or device ID, a local path, the worker port or a token. Use the placeholders `<host name>`, `<device name>`, `<port>`.

## 1. Read first

A **memory operation** is any of these: starting, restarting or diagnosing the claude-mem worker; reading or changing claude-mem settings (`settings.json` in the data directory); cloud sync; watch roots; `/claude-mem:learn-codebase`; writing, saving or searching memory records or notes.

**Before a memory operation, read in full:**

1. the `memory` section of `AGENTS.md`,
2. this file,
3. [`docs/instructions/learn-codebase.md`](learn-codebase.md), with the two other parts it lists.

Then start the operation.

## 2. Default check

Run it at the start of every memory operation, after a claude-mem update or reinstall, and when a hook reports "worker unreachable" or a sync error:

```sh
python3 -I scripts/check-claude-mem.py          # Windows: py -3 -I scripts\check-claude-mem.py
```

It is read-only and prints no name, ID, path or token. Each line is PASS, WARN or FAIL; the exit code is 1 when a line fails.

| # | Check | Pass | On failure |
| :-- | :-- | :-- | :-- |
| 1 | Worker health (`/api/health`) | `status ok`, `initialized true` | Section 3 |
| 2 | Cloud sync (`/api/sync/status`, two reads 20 s apart) | `lastError` empty, and the pending total is 0 or falls | Read the error kind; for `X-Device-Name` see section 4 |
| 3 | `CLAUDE_MEM_CLOUD_SYNC_DEVICE_NAME` | printable ASCII only | Section 4 |
| 4 | `CLAUDE_MEM_CLOUD_SYNC_DEVICE_ID` | set | Never change, delete or print it (section 4.3) |
| 5 | The host name | printable ASCII | WARN only: a reinstall or a new sync login writes the host name into the device name again; run the check again afterwards |
| 6 | Bun | on `PATH`, in `~/.bun/bin`, or `BUN` / `BUN_PATH` / `BUN_INSTALL` in settings | A hook cannot start a dead worker again without Bun (seen on 2026-12-06) |

Do not judge sync by `sync-health.json` alone: in claude-mem 17.2.4 its `lastSuccessAt` stayed empty while uploads succeeded. Use `/api/sync/status`.

## 3. "Worker unreachable" from a hook

The message reads "claude-mem worker unreachable for N consecutive hooks". Prompts are not blocked.

1. Run the default check. If the worker answers now, the outage is over; do not restart it.
2. Look for the cause in the claude-mem logs (`logs/` in the data directory): a restart, a spawn failure in `runner-errors.log` (on 2026-12-06: "Bun runtime not found"), or a busy worker.
3. Restart only if the worker does not answer, and tell the other sessions first: every session on the computer shares this worker. Use `curl -s -X POST http://127.0.0.1:<port>/api/admin/restart` (or `npx claude-mem restart`), then run the check again. If it keeps failing: `npx claude-mem doctor`.
4. Never delete marker files such as `CAPTURE_BROKEN`; they are diagnostics.

On 2026-12-09 a session reported six unreachable hooks after the restart in section 4. The worker answered in under 10 ms afterwards and Bun was on `PATH`. The cause was not proven: the restart and about a minute of start-up work, or a busy worker (about 60 % CPU while it uploaded the backlog).

## 4. Fix record: cloud sync failed on a non-ASCII device name (2026-12-09)

### 4.1 Symptom

Every session start printed, for about 47 hours and 287 attempts:

```text
Cloud sync has been failing for about 47 hours (287 attempts). New memories are saved locally and queued; they upload once the sync server accepts them. Last error: Header 'X-Device-Name' has invalid value: '<device name>'
```

The device name contained Chinese characters. New memories stayed in the local queue (about 17,000 observations, 600 mutations).

### 4.2 Cause

- HTTP header values must be ISO-8859-1 byte strings. Node's `fetch` and WebSocket clients throw "Header ... has invalid value" for any other character, **before the request leaves the computer**. So the sync server never saw the requests.
- claude-mem sends `CLAUDE_MEM_CLOUD_SYNC_DEVICE_NAME` in the `X-Device-Name` header of every sync request. Its default, and the value the sync login writes, is the host name (`os.hostname()`).
- On macOS that is the `HostName` (`scutil --get HostName`), not the computer name of the Sharing settings, and not anything in iTerm2.

### 4.3 False leads

- **iTerm2.** The question was whether an iTerm2 setting changes the name. It does not: the value comes from the operating system's host name.
- **The device ID.** The name and the ID are different settings. Changing `CLAUDE_MEM_CLOUD_SYNC_DEVICE_ID` would have made things worse: the queued operations carry the old ID, and the hub rejects them after a new ID is minted (claude-mem issue #3964, closed by PR #3973). The ID was not touched, so no redirect was needed and no local memory was lost.

### 4.4 Steps

1. Back up `settings.json` next to it (`settings.json.bak-devicename-<date>`). It holds the sync token in plain text: never print, commit or paste it, or its backups.
2. Change only `CLAUDE_MEM_CLOUD_SYNC_DEVICE_NAME` to a printable-ASCII name, with a script that parses and rewrites the JSON (`json.load`, change one key, write to a temporary file, `os.replace`). Check that the number of keys and the device ID are unchanged.
3. Restart the worker so that it reads the setting: `POST /api/admin/restart` (section 3, step 3).
4. Verify with `/api/sync/status`: `lastError` empty, pending counts falling. On 2026-12-09 mutations fell from 615 to 295 within minutes and later to 0.
5. Run the default check.

### 4.5 Side effects seen

- A transient `database is locked` sync error right after the restart; it cleared by itself within a minute.
- "Discarding stale memory_session_id from previous worker instance" warnings: the observers of open sessions start again after a restart.
- Other sessions may report "worker unreachable" (section 3).
- An agent's sandbox may refuse writes to the claude-mem data directory ("Operation not permitted"); the change needs the sandbox off, with the owner's approval.

### 4.6 Lasting risk and the code fix

- A claude-mem reinstall or a new sync login writes the host name into the device name again, so check 5 warns while the host name is not ASCII. The lasting fix on the computer is an ASCII host name (`sudo scutil --set HostName <name>` on macOS); that is the owner's decision.
- A code fix was written and tested (141 sync tests passed): the client percent-encodes a non-ASCII device name and adds `X-Device-Name-Encoding: uri`, and the sync services decode it. **Owner, 2026-12-09: keep it local; nothing is published upstream** (no fork, issue or pull request).
