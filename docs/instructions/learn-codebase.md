# learn-codebase: setup, ingestion, notes and skills

Read this before running `/claude-mem:learn-codebase` in this repository. Rules of the tag `memory`: [`AGENTS.md`](../../AGENTS.md), [`docs/instructions/memory.md`](memory.md) and the skill [`cyl-memory`](memory-checklist.md).

It records what we learned on 2026-11-29 with **claude-mem 17.0.2** on Windows, and the layout decided on 2026-12-16. Plugin behavior can change between versions, so recheck it on a newer one. Statements marked *(code reading)* come from reading the plugin's bundled code and were not tested.

This repository is **public**. Treat everything in `docs/instructions/learn-codebase/` as published once committed.

## Parts of this guide

The guide is three files, so that each stays under 200 lines. **Read all three in full.** Section numbers run across them.

| File | Sections |
| :-- | :-- |
| This file | Run outputs, placeholders, 0 to 2, notes index |
| [`learn-codebase-run.md`](learn-codebase-run.md) | 3 to 5: requests, verification, privacy, commit, routine |
| [`learn-codebase-publish.md`](learn-codebase-publish.md) | 6 to 9: skills, mirror, plugin, checklist |

## What a run produces

1. **Notes:** one stable set in `OUTPUT_DIR` (default `docs/instructions/learn-codebase/notes/`), updated in place (section 1).
2. **Skills:** edited in `SKILLS_DIR` (default `.agents/skills/`) while the agents read (section 6).
3. **The mirror:** the skills reach the Swift source mirror with each release tag, first with 1.5.3 (2026-12-17, section 7); its front page shows how to integrate with them.
4. **The plugin:** integrators install the skills with `claude plugin` (section 8).

## Placeholders

| Placeholder | Meaning |
|---|---|
| `<repo path>` | Absolute path of this repository on the current computer |
| `<port>` | `CLAUDE_MEM_WORKER_PORT` in the claude-mem settings |
| `<YYYY-MM-DD>` | Date of the run (inside a note header and in `CHANGES.md` only, never in a file or folder name) |
| `<OS user name>`, `<full name>`, `<cloud folder>` | Your own values. Never write them into this repository |

## 0. Preflight: is this repository a watch root?

Run this **before every run**. It is read-only: it opens `~/.claude-mem/settings.json` for reading, prints one word and never prints another project's path or any other setting. Save it outside the repository (for example as `check_watch_root.py`) and run it from inside the repository:

```python
import json, os, subprocess, sys

PROJECT = "CYLDeallocBlockExecutor"
repo = subprocess.check_output(["git", "rev-parse", "--show-toplevel"], text=True).strip()
output_dir = os.path.realpath(os.path.join(repo, sys.argv[1] if len(sys.argv) > 1 else "docs/instructions/learn-codebase/notes"))
try:
    with open(os.path.expanduser("~/.claude-mem/settings.json"), encoding="utf-8") as f:
        roots = json.loads(json.load(f).get("CLAUDE_MEM_MEMORY_WATCH_ROOTS") or "[]")
except (OSError, ValueError):
    print("MISSING")
    sys.exit(1)
found = False
for root in roots:
    base = os.path.realpath(os.path.expanduser(root.get("path", "")))
    if root.get("project") == PROJECT and (output_dir == base or output_dir.startswith(base + os.sep)):
        found = True
print("OK" if found else "MISSING")
sys.exit(0 if found else 1)
```

Run it with `python3 -I check_watch_root.py` (default OUTPUT_DIR) or `python3 -I check_watch_root.py <OUTPUT_DIR relative to the repository>`.

- **OK:** go on.
- **MISSING: stop the run.** Do not create or repair `settings.json` by hand and do not print the file. Append the entry with the script of section 2 (it makes a backup first; changing the settings is the owner's decision, so ask when the session may not do it), restart the worker (section 2), verify ingestion (section 3.2), then run this check again. Only then start the run.
- Never write another project's path or name into notes, commits or pull requests.
- Also run `python3 -I scripts/check-claude-mem.py` (worker, sync, device name; [`memory.md`](memory.md), section 2).

## 1. One stable set of notes

### Decision

Keep **one set of notes** in `OUTPUT_DIR`, update it in place, and record every run in an append-only log. Do **not** create a folder per run. Decided by the owner's request of 2026-12-16 (run weekly and before every release; update the skills from the result), after this comparison:

| | A. A dated folder per run | B. One set updated in place |
|---|---|---|
| Size per year | 52 weekly runs × about 160 KB = about 8 MB of near-duplicate Markdown in a public repository; the two runs of 2026-11-29 already weigh 165 KB | About 165 KB, growing only with the code |
| claude-mem records | Every folder is a new path, so every run creates a full new set of records (the path is part of the fingerprint), and the 500-files-per-root limit is reached in about two years | A changed file adds one revision; unchanged files add nothing (but old revisions stay) |
| Staleness | An old folder looks current and carries wrong line numbers and fixed findings (the notes of 2026-11-29 say so themselves) | Each note names the commit it describes; a stale note is visible in the header and in `CHANGES.md` |
| Review cost | The reviewer reads a new 160 KB set each week | The reviewer reads the diff of the changed notes only |
| History | Folders keep old snapshots | Git history keeps them (`git log -- <note>`) |
| Risk | Links between runs break | A moved file starts new claude-mem records once (done once, see `CHANGES.md`) |

**Recommendation: B, one set.** Git is the archive; a dated folder duplicates it.

### Layout (stable names, no dates in any name)

| File | Contents |
|---|---|
| `report.md` | Entry page: what the set covers, the commit it describes, a table of the notes |
| `notes-<area>-<n>.md` | One note per area (`architecture`, `ios`, `android`, `flutter`, `harmonyos`, `react-native`, `miniprogram`, `cross-platform`, `findings`, `tests`, `build-ci`, ...). `<n>` is the file number inside the area: start at 1; add 2 when a note would pass 48 KB |
| `CHANGES.md` | **Append-only** log of runs: date, mode, commit read, areas re-read, notes changed, skills changed, mirror commit. Never edit an old entry |
| `file-inventory*.tsv`, `probes/` | Inventories and probe code (not imported by claude-mem; only `.md` files are) |

Rules:

- **Header.** Every note starts with: the commit read, the date, and the word *unverified* unless the maintainer reviewed it, in the form of section 4.4.
- **Size.** Keep each file under **64 KB** (claude-mem skips larger files; see section 3.2). The largest note, `notes-api-index-1.md`, is 54 KB: split it into `-2` before it passes 60 KB.
- **Where.** `OUTPUT_DIR` must be inside this repository, not git-ignored, and not `~/.claude-mem/deliverables` (section 3.1).
- **Migrations** use `git mv` so history follows. The run of 2026-12-16 moved the two dated folders of 2026-11-29 into `notes/`; see `CHANGES.md`. The moved files started new claude-mem records.

### Where the notes go, and what we learned about claude-mem

- The learn-codebase skill has **no output path option**. It only asks the agent to read every source file in full. So give `OUTPUT_DIR` in your prompt (section 3.1).
- We found no setting that moves only the claude-mem deliverables folder *(code reading)*. It is `deliverables/` inside the data directory. `CLAUDE_MEM_DATA_DIR` moves the **whole** data directory, database included. Do not change it for this purpose.
- **Start the session in the repository folder.** Our session started in the parent folder, and its own memory records went under the parent folder's name, not this repository's. We expect a session started here to use `CYLDeallocBlockExecutor`, which matches the watch root; we did not test that.
- **Writing straight into `~/.claude-mem/deliverables/` does not register a deliverable.** The files we wrote there were only ordinary files. For another repository's notes in the same folder, the hook log said the path was outside the checkout and the temp folders and was not copied.
- **Do not register notes inside the repository as `work_product`.** That copies them back into the deliverables folder *(code reading)*, leaving two copies that do not sync.
- **Avoid hiding the notes with `.gitignore` as a way to keep them private.** Ignored files that a session writes inside its checkout are treated as deliverables and copied *(code reading)*.

## 2. Reconfiguring CLAUDE_MEM_MEMORY_WATCH_ROOTS

This setting makes claude-mem import Markdown files from a folder as memory records. It is stored **per computer** and is not part of the repository.

**File:** `settings.json` in the claude-mem data directory, by default `~/.claude-mem/settings.json`.

> **Warning:** this file can hold a cloud sync token in plain text, and so can every backup copy of it. Never commit it, paste it into a chat or an issue, or print the whole file.

**Format.** The value is a JSON array **stored as a string**, so it is escaped twice. Before escaping, it looks like this:

```json
[{"path": "<repo path>/docs/instructions/learn-codebase", "project": "CYLDeallocBlockExecutor"}]
```

| Rule | Detail |
|---|---|
| Entries | At most 8 *(code reading)*. Several repositories can share the list, so **add to it; do not overwrite it** |
| `path` | Absolute, or starting with `~/`, which is expanded to the home directory *(code reading)* |
| `project` | The name the records are stored and searched under. Use `CYLDeallocBlockExecutor` |
| Scope | Point at `docs/instructions/learn-codebase`, not the whole `docs/` folder |

**Use a script instead of escaping by hand.** Save this outside the repository as `add_watch_root.py`:

```python
import json, os, shutil, sys, time

settings_path, repo_path, project = sys.argv[1:4]
notes = os.path.join(os.path.abspath(repo_path), "docs", "instructions", "learn-codebase")
if not os.path.isdir(notes):
    sys.exit("Folder not found: " + notes)

with open(settings_path, encoding="utf-8") as f:
    settings = json.load(f)

key = "CLAUDE_MEM_MEMORY_WATCH_ROOTS"
if key not in settings:
    sys.exit(key + " is not a top-level key; check the file layout of this claude-mem version")

roots = json.loads(settings[key] or "[]")
# Keep the other repositories; replace only the entry for this project.
roots = [r for r in roots if r["project"] != project]
roots.append({"path": notes, "project": project})
if len(roots) > 8:
    sys.exit("claude-mem accepts at most 8 watch roots; remove one first")

backup = settings_path + ".bak-watchroots-" + time.strftime("%Y%m%d-%H%M%S")
shutil.copy2(settings_path, backup)
settings[key] = json.dumps(roots)  # the value is a JSON string inside a JSON file
with open(settings_path, "w", encoding="utf-8", newline="\n") as f:
    json.dump(settings, f, indent=2, ensure_ascii=False)
    f.write("\n")

print("Watch roots now:", ", ".join(r["project"] for r in roots))
print("Backup:", os.path.basename(backup))
```

Run it with Python 3:

```sh
python -I add_watch_root.py ~/.claude-mem/settings.json "<repo path>" CYLDeallocBlockExecutor
```

The script replaces an existing entry with the same project name, keeps the others, and makes a backup first. It rewrites the whole file with two-space indentation.

**Restart the worker.** The watcher is created only when the worker starts. All open sessions share this worker, so restart it when a short interruption is acceptable.

```sh
curl -s http://127.0.0.1:<port>/api/health                  # note the pid
curl -s -X POST http://127.0.0.1:<port>/api/admin/restart
curl -s http://127.0.0.1:<port>/api/health                  # after a few seconds: new pid, "initialized":true
```

## Notes index

| File | What it is | Commit described |
|---|---|---|
| [`notes/report.md`](learn-codebase/notes/report.md) | Entry page of the set, then `notes-findings-1.md` | `505d187` (Windows run of 2026-11-29) |
| [`notes/notes-macos-run-1.md`](learn-codebase/notes/notes-macos-run-1.md) | macOS run: test runs, new findings, re-check (adds to the row above) | `f935876` |
| [`notes/CHANGES.md`](learn-codebase/notes/CHANGES.md) | Log of runs | |
