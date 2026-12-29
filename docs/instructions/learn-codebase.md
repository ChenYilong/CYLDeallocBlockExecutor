# learn-codebase: setup, ingestion, notes and skills

Read this before running `/claude-mem:learn-codebase` in this repository. Rules of the tag `memory`: [`AGENTS.md`](../../AGENTS.md), [`docs/instructions/memory.md`](memory.md) and the skill [`cyl-memory`](memory-checklist.md).

It records what we learned on 2026-11-29 with **claude-mem 17.0.2** on Windows, and the layout decided on 2026-12-16. Plugin behavior can change between versions, so recheck it on a newer one. Statements marked *(code reading)* come from reading the plugin's bundled code and were not tested.

This repository is **public**. Treat everything in `docs/learn-codebase/` as published once committed.

## What a run produces

1. **Notes:** one stable set in `OUTPUT_DIR` (default `docs/learn-codebase/notes/`), updated in place (section 1).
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
output_dir = os.path.realpath(os.path.join(repo, sys.argv[1] if len(sys.argv) > 1 else "docs/learn-codebase/notes"))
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
[{"path": "<repo path>/docs/learn-codebase", "project": "CYLDeallocBlockExecutor"}]
```

| Rule | Detail |
|---|---|
| Entries | At most 8 *(code reading)*. Several repositories can share the list, so **add to it; do not overwrite it** |
| `path` | Absolute, or starting with `~/`, which is expanded to the home directory *(code reading)* |
| `project` | The name the records are stored and searched under. Use `CYLDeallocBlockExecutor` |
| Scope | Point at `docs/learn-codebase`, not the whole `docs/` folder |

**Use a script instead of escaping by hand.** Save this outside the repository as `add_watch_root.py`:

```python
import json, os, shutil, sys, time

settings_path, repo_path, project = sys.argv[1:4]
notes = os.path.join(os.path.abspath(repo_path), "docs", "learn-codebase")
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

## 3. Requests, and verifying ingestion

### 3.1 The request format

Every request to learn the codebase carries these values. The learn-codebase skill has no output option, so give **both paths verbatim to every agent** you start:

| Value | Meaning | Default |
|---|---|---|
| `OUTPUT_DIR` | Where the notes are written | `docs/learn-codebase/notes/` |
| `SKILLS_DIR` | Where the skills are edited | `.agents/skills/` |
| Mode | `weekly` or `release <tag>` (section 5) | `weekly` |

Before the first agent starts, check: `OUTPUT_DIR` is inside the repository (`git rev-parse --show-toplevel`), `git check-ignore <OUTPUT_DIR>` prints nothing, and it is not under `~/.claude-mem/deliverables`. Then run section 0.

Prompt to use:

```text
/claude-mem:learn-codebase
OUTPUT_DIR = docs/learn-codebase/notes/
SKILLS_DIR = .agents/skills/
Mode = weekly            (or: release <tag>)
Read docs/instructions/learn-codebase.md first and follow sections 1, 5 and 6.
Write notes only into OUTPUT_DIR, with the stable names of section 1; append the run to OUTPUT_DIR/CHANGES.md.
Update the skills in SKILLS_DIR while you read, area by area (section 6); verified facts only.
Label each finding as reproduced, read only, or unverified.
Do not write local paths, user names, e-mail addresses or credentials into these files.
Do not register these files as work_product. Do not commit.
```

### 3.2 Verifying ingestion

Count the imported records and distinct files. This uses only the Python standard library:

```sh
python -I -c "import sqlite3,os,pathlib; u=pathlib.Path(os.path.expanduser('~/.claude-mem/claude-mem.db')).as_uri()+'?mode=ro'; print(sqlite3.connect(u,uri=True).execute(\"select count(*), count(distinct json_extract(metadata,'$.sourcePath')) from observations where project='CYLDeallocBlockExecutor' and json_valid(metadata) and json_extract(metadata,'$.source')='memory-file'\").fetchone())"
```

The second number should equal the number of `.md` files under `docs/learn-codebase/`. The first is larger after edits.

Then search with the project name:

```sh
curl -s -G http://127.0.0.1:<port>/api/search --data-urlencode "query=lifecycle findings" --data-urlencode "project=CYLDeallocBlockExecutor"
```

What the watcher does *(code reading, apart from the import and revisions we observed)*:

- Reads `.md` files only. `.tsv` lists, scripts and text output are not imported.
- Skips files larger than **64 KB**. The largest note so far, `notes-api-index-1.md`, is about 54 KB. Split a note before it reaches the limit.
- Stops at 500 files per root and a folder depth of 8.
- Skips symbolic links and names that start with a dot.
- Stores **each changed version as a new record**. Old versions stay.
- A different repository path produces new records, because the path is part of each record's fingerprint.

Records under this project are not part of the start-up timeline of a session that uses another project name (with `CLAUDE_MEM_CONTEXT_PROJECTS=current`). Search with the project name, or work from the repository folder.

The notes exist on disk only while the checked-out branch contains them. On other branches the watcher finds nothing new; records already stored remain.

**Ingestion happens before review.** The watcher imports a file shortly after it is written. Redacting it later does not remove the earlier version from the local database. So keep secrets out of this folder from the start.

## 4. Removing private information and committing

Do these in order. Commit and push only when the repository owner asks for it.

### 4.1 Prepare

1. Check whether the repository is public: `gh repo view --json visibility`.
2. Use a separate branch for the notes. Do not add them to the branch of an unrelated open pull request. Check which commits the new branch carries compared with `master` before you open a pull request.
3. Follow the repository rules in [`instructions.md`](../../instructions.md): add a TODO entry with the verbatim prompt to the task log in [`docs/Lifecycle-Callbacks.md`](../Lifecycle-Callbacks.md), and use the commit format and author line given there.
4. **A verbatim prompt can contain local paths.** Shorten them to `~/...` and add a visible note saying so. Do this **before the first `git add`**, so that git history never needs rewriting.

### 4.2 Scan for personal data

Put the patterns in a file **outside the repository**. A pattern file avoids shell quoting mistakes, which broke our inline searches. Replace the placeholders with your real values there, never here.

```text
(^|[^A-Za-z])[A-Za-z]:[\\/]
[\\/]Users[\\/]
[\\/]home[\\/][a-z]
<OS user name>
<full name>
<cloud folder>
App[D]ata
One[D]rive
scratch[p]ad
\.claude[\\/](projects|plugins)
[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}
[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}
```

Also add any local worktree folders and lock-file paths you used.

```sh
grep -rniE -f <pattern file> docs/learn-codebase
git diff docs/ | grep '^+' | grep -niE -f <pattern file>
```

Review every match. In our run:

- Image names such as `name@2x.png` matched the e-mail pattern and are harmless.
- The first pattern asks for a non-letter before the drive letter, so that `http://` does not match.
- Identifiers that are already public in the repository were kept: the GitHub account in URLs, bundle identifiers, and tracked `xcuserdata` paths in the file inventory. Removing the last would make the inventory disagree with `git ls-files`.
- A local lock-file path was removed from one note.

### 4.3 Scan for credentials

First, a keyword search. Read each matching line:

```sh
grep -rniE "secret|token|passw|api[_-]?key|private[_ -]?key|credential|keystore|bearer|signing" docs/learn-codebase
```

These commands also match their own lines in this guide.

Most matches in code notes are identifiers. Ours were `signingConfigs`, `scrollToken`, `windowToken` and two mentions of `keystore`. Do not copy the contents of any key or keystore file into the notes.

Second, a search for common credential formats. A clean result does not prove that there is no secret.

```sh
grep -rnE "ghp_[A-Za-z0-9]{20}|github_pat_|sk-[A-Za-z0-9_-]{20}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY|eyJ[A-Za-z0-9_-]{20,}\." docs/learn-codebase
```

### 4.4 Mark what nobody has reviewed

Put this at the top of every note, with the correct commit:

```markdown
> **Not reviewed.** AI-generated notes on commit `<commit>`; the maintainer has not checked them. Of the findings, only what is marked reproduced / `[probe]` was reproduced by running code; `[read]`, `[doc]` and `[unverified]` statements were not run.
```

In findings tables, spell out the evidence for each row, for example "read only, not reproduced". If something was reproduced on only one platform, say which. Check line numbers and quoted claims against the repository before publishing. In our run, reading more files changed several earlier findings.

### 4.5 Stage, check, commit and push

1. Stage exact paths only, for example `git add docs/learn-codebase docs/Lifecycle-Callbacks.md`. Do not use `git add .`.
2. Check the list with `git diff --cached --name-status`. It must not contain `._*` files, settings files or backups.
3. Run the scans of 4.2 and 4.3 again on the staged additions: `git diff --cached | grep '^+' | grep -niE -f <pattern file>`.
4. Run `git diff --cached --check`.
5. Confirm that `git config user.email` is the address the repository rules require.
6. Mark the task log entry DONE, commit, then push. Confirm with `git ls-remote --heads origin <branch>` that the remote commit equals `git rev-parse HEAD`.

Cleaning the committed files does not change old records in the local claude-mem database. If you use claude-mem cloud sync, check what it uploads; we did not verify that.

## 5. Routine: weekly and before every release

| Mode | When | What to read |
|---|---|---|
| `weekly` | Once a week | **Incremental.** Read `CHANGES.md` for the last commit read, then `git diff --stat <last commit read>..HEAD`. Re-read only the areas that changed (section 6 maps files to areas). If nothing changed outside `docs/` and `OUTPUT_DIR`, skip the run and add one line to `CHANGES.md` |
| `release <tag>` | **Before each release tag is created** | A **full pass** on the release commit, plus every area changed since the previous release tag (`git diff --stat <previous tag>..HEAD`). Finish it, merge the skill pull request (section 7) and only then tag, so the tag carries the skills and the mirror gets them. Update the version pins in the integration skill in the same pull request: `scripts/release.sh bump` edits the `from:` lines with a repository URL in the skill too; the Maven, pub.dev and npm versions there are set by hand |

Every run: section 0 first; one branch and one pull request for notes and skills together; follow section 4 before committing, and the owner approves committing generated notes.

## 6. Skills are updated while reading

The maintainer skills' `SKILL.md` files under `.agents/skills/` are pointers; their text is in `docs/instructions/` (see its [index](README.md)). Edit the text there. The integrator skill keeps its text in its `SKILL.md`.

Skills are edited **while the agents read, one area at a time**, not after the whole run:

1. Read the area. Write its note.
2. **Verify** each fact that would change what an integrator or maintainer does: find it in the code, or run the check (a test, a build, `swift package` resolution, `claude plugin validate .`). A fact that is only read, guessed or from a note marked *unverified* is a lead: it stays in the note and **never goes into a skill**.
3. Edit the matching skill at once (table below), then add a line to `CHANGES.md`: skill, what changed, how it was verified.
4. **One owning agent per skill.** Two agents never edit the same `SKILL.md`; a finding for another agent's skill is handed over as a line (area, fact, evidence) in that agent's notes.
5. If `SKILLS_DIR` is write-protected, write the edit as a patch file in `OUTPUT_DIR` (`skills-<name>.patch`) and ask the owner. Do not work around it.

| Changed area | Skill to update | Kind |
|---|---|---|
| `CYLDeallocBlockExecutor/`, `Package.swift`, `*.podspec`, `Cartfile` (iOS API, install, minimum versions) | `cyl-dealloc-block-executor-integration` (sections 1, 2, 4) | integrator |
| `Android/`, `Flutter/`, `ReactNative/`, `HarmonyOS/`, `MiniProgram/` (API, install, host wiring) | `cyl-dealloc-block-executor-integration` (section 3) | integrator |
| New or renamed public names | `cyl-naming` | maintainer |
| `Example/`, `docs/instructions/` example rules, tag list, tab bar, backgrounds | `cyl-example-demo` | maintainer |
| App icons and shared images, ports | `cyl-resources` | maintainer |
| `.github/workflows/`, `Tests/run-local-ci.sh`, CI scripts | `cyl-ci-wait` | maintainer |
| Git rules, `scripts/release.sh`, `scripts/sync-swift-mirror.sh` | `cyl-git` | maintainer |
| Simulator and Xcode run rules | `cyl-simulator-run` | maintainer |
| claude-mem, watch roots, this guide | `cyl-memory` | maintainer |

**Integrator or maintainer.** A skill about *using or integrating the component* (API map, install, project and deployment settings) is an integrator skill and is listed in `.claude-plugin/plugin.json`. A skill about *this repository's own process* (git, CI waiting, sessions, scripts, docs upkeep, release, demos, simulator, memory) is a maintainer skill: it still syncs to the mirror, but plugin.json does not list it. The owner can change the split (record it in the task log).

## 7. Publishing the skills to the mirror

The Swift source mirror is **`<PROJECT>-Swift`**, here `ChenYilong/CYLDeallocBlockExecutor-Swift`. Rules:

- The skills are edited **in this repository** and published **from the mirror's tags**. **Never edit the mirror by hand:** `scripts/sync-swift-mirror.sh` replaces everything in it except `.git` from a fixed list of paths (`Package.swift`, `CYLDeallocBlockExecutor/`, `LICENSE`, and `.agents/skills/` and `.claude-plugin/` when the tag has them), so a file pushed by hand is deleted by the next sync.
- **Every link meant for an integrator points at the mirror** (its front page, `.agents/skills/` and `.claude-plugin/` at a tag), not at the source repository.
- **The sync works by tag, not by branch.** It needs a pushed tag, and a tag that is already in the mirror is skipped ("already exists; nothing to do"). So **skills reach the mirror only with the next new release tag**; they cannot be pushed to an existing tag. Creating the tag is the owner's decision (`ask-owner`).

After a run:

1. **Refresh the mirror front page.** The page is generated from the template `scripts/swift-mirror-README.md` (placeholders `@TAG@`, `@SHA@`). Update its section "Integrate with the agent skills" from the verified skills, with four rules: the table equals the skills listed in `plugin.json`; the versions (iOS 15 from `Package.swift` `platforms`, Swift tools version from its first line) match the manifests read in this run; no unverified lead; the edit is in the **same pull request** as the skill edits.
2. Merge that pull request first (the owner merges).
3. The owner tags the release. The Release workflow syncs the mirror (secret `SWIFT_MIRROR_TOKEN`, never printed); to run it by hand from the repository root: `bash scripts/release.sh mirror <tag>`.
4. **Verify:** `gh api repos/ChenYilong/CYLDeallocBlockExecutor-Swift/contents/.agents/skills` lists the skills; open the mirror's front page and check the section renders and its commands match section 8.
5. Record the mirror commit in `CHANGES.md`.

Before the first real sync, the mirror's GitHub description (set by the owner) still says "Package.swift and library sources only"; updating it is an owner item.

## 8. The Claude plugin for integrators

Files: `.claude-plugin/plugin.json` (plugin `cyldeallocblockexecutor-skills`, `skills` = an **array** of `./.agents/skills/<name>` paths, one per integrator skill, each a directory) and `.claude-plugin/marketplace.json` (marketplace `cyldeallocblockexecutor`, one plugin with `source "./"`). Check with `claude plugin validate .` after every change.

**A new integrator skill is not exposed until its path is added to `plugin.json`.** A maintainer skill is never added.

Commands for an integrator (pin the tag; the skills then match the library):

```sh
claude plugin marketplace add ChenYilong/CYLDeallocBlockExecutor-Swift#<tag>
claude plugin install cyldeallocblockexecutor-skills@cyldeallocblockexecutor
claude plugin list
claude plugin marketplace update cyldeallocblockexecutor     # when a new tag is out
claude plugin update cyldeallocblockexecutor-skills@cyldeallocblockexecutor
claude plugin uninstall cyldeallocblockexecutor-skills@cyldeallocblockexecutor
```

Skills appear as `/cyldeallocblockexecutor-skills:<skill>`. Without the plugin, copy `.agents/skills/` from the same tag of the mirror.

## 9. Checklist for a run

- [ ] Section 0: preflight printed OK; `scripts/check-claude-mem.py` has no FAIL.
- [ ] Request carries `OUTPUT_DIR`, `SKILLS_DIR` and the mode; `OUTPUT_DIR` is inside the repository, not ignored, not in the deliverables folder (3.1).
- [ ] Weekly: only changed areas re-read, or the run skipped with a line in `CHANGES.md`. Release: full pass before the tag (5).
- [ ] One stable set: stable names, no dates in names, header with commit, date and *unverified*, every file under 64 KB (1).
- [ ] Skills edited per area while reading, verified facts only, one owning agent per skill, patch file if write-protected (6).
- [ ] `CHANGES.md` got an appended entry (commit read, areas, notes, skills, mirror commit).
- [ ] Mirror front page section refreshed with the four rules; `plugin.json` matches the table; `claude plugin validate .` passes (7, 8).
- [ ] Privacy scans of 4.2 and 4.3 are clean on the staged changes; the owner approved committing the notes (4).
- [ ] After the tag: the mirror lists `.agents/skills`, its front page checked, the mirror commit recorded (7).

## Notes index

| File | What it is | Commit described |
|---|---|---|
| [`notes/report.md`](../learn-codebase/notes/report.md) | Entry page of the set, then `notes-findings-1.md` | `505d187` (Windows run of 2026-11-29) |
| [`notes/notes-macos-run-1.md`](../learn-codebase/notes/notes-macos-run-1.md) | macOS run: test runs, new findings, re-check (adds to the row above) | `f935876` |
| [`notes/CHANGES.md`](../learn-codebase/notes/CHANGES.md) | Log of runs | |
