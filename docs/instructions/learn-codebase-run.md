# learn-codebase: requests, privacy, commit and routine (sections 3 to 5)

Part of the learn-codebase guide; start at [`learn-codebase.md`](learn-codebase.md), which lists all parts and section numbers.

## 3. Requests, and verifying ingestion

### 3.1 The request format

Every request to learn the codebase carries these values. The learn-codebase skill has no output option, so give **both paths verbatim to every agent** you start:

| Value | Meaning | Default |
|---|---|---|
| `OUTPUT_DIR` | Where the notes are written | `docs/instructions/learn-codebase/notes/` |
| `SKILLS_DIR` | Where the skills are edited | `.agents/skills/` |
| Mode | `weekly` or `release <tag>` (section 5) | `weekly` |

Before the first agent starts, check: `OUTPUT_DIR` is inside the repository (`git rev-parse --show-toplevel`), `git check-ignore <OUTPUT_DIR>` prints nothing, and it is not under `~/.claude-mem/deliverables`. Then run section 0.

Prompt to use:

```text
/claude-mem:learn-codebase
OUTPUT_DIR = docs/instructions/learn-codebase/notes/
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

The second number should equal the number of `.md` files under `docs/instructions/learn-codebase/`. The first is larger after edits.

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
grep -rniE -f <pattern file> docs/instructions/learn-codebase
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
grep -rniE "secret|token|passw|api[_-]?key|private[_ -]?key|credential|keystore|bearer|signing" docs/instructions/learn-codebase
```

These commands also match their own lines in this guide.

Most matches in code notes are identifiers. Ours were `signingConfigs`, `scrollToken`, `windowToken` and two mentions of `keystore`. Do not copy the contents of any key or keystore file into the notes.

Second, a search for common credential formats. A clean result does not prove that there is no secret.

```sh
grep -rnE "ghp_[A-Za-z0-9]{20}|github_pat_|sk-[A-Za-z0-9_-]{20}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY|eyJ[A-Za-z0-9_-]{20,}\." docs/instructions/learn-codebase
```

### 4.4 Mark what nobody has reviewed

Put this at the top of every note, with the correct commit:

```markdown
> **Not reviewed.** AI-generated notes on commit `<commit>`; the maintainer has not checked them. Of the findings, only what is marked reproduced / `[probe]` was reproduced by running code; `[read]`, `[doc]` and `[unverified]` statements were not run.
```

In findings tables, spell out the evidence for each row, for example "read only, not reproduced". If something was reproduced on only one platform, say which. Check line numbers and quoted claims against the repository before publishing. In our run, reading more files changed several earlier findings.

### 4.5 Stage, check, commit and push

1. Stage exact paths only, for example `git add docs/instructions/learn-codebase docs/Lifecycle-Callbacks.md`. Do not use `git add .`.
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
