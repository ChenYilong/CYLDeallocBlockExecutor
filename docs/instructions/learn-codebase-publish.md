# learn-codebase: skills, mirror, plugin and checklist (sections 6 to 9)

Part of the learn-codebase guide; start at [`learn-codebase.md`](learn-codebase.md), which lists all parts and section numbers.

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
