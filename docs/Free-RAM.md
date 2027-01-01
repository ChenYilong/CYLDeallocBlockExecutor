# Free RAM before simulator debugging

Scripts that quit heavy apps, shut down idle simulators and quiet the displays, so a simulator run has memory to spare.
Run them by hand. Every script is a **dry run unless you pass `--yes`**, so read the output first.

The entry points `Free-RAM.sh` and `Free-RAM.ps1` were in the repository root until 25 December 2026; they are in `scripts/` now.

## macOS

Start with [`Free-RAM.sh`](../scripts/Free-RAM.sh) in [`scripts/`](../scripts/). The scripts it uses live in [`scripts/free-ram/`](../scripts/free-ram/), next to the Windows ones. Run every command from the repository root in a terminal. Ported on 2026-12-08 from CYLTableViewPlaceHolder, where they were tested on 2026-11-30.

| Script | What it does |
| :-- | :-- |
| [`Free-RAM.sh`](../scripts/Free-RAM.sh) | The entry point. Passes all its options to the main script |
| [`free-ram-macos.sh`](../scripts/free-ram/free-ram-macos.sh) | The main script, in steps: `apps`, `tools`, `simulators`, `lock`, `finder`, `display`, `system`, `terminal` (below) |
| [`macos-simulators.sh`](../scripts/free-ram/macos-simulators.sh) | Lists simulators as active or idle, shuts down idle ones, restarts at most two, and **force-restarts one simulator even while it is in use** |
| [`macos-lock.sh`](../scripts/free-ram/macos-lock.sh) | The shared lock of this Mac (`/tmp/cyl/heavy.lock`, also `/tmp/heavy.lock`): status, acquire, release, reset |
| [`macos-display.swift`](../scripts/free-ram/macos-display.swift) | Mirrors every display, dims them, and restores both |

What each step does:

| Step | Action |
| :-- | :-- |
| `apps` | Quits CleanMyMac, WeChat DevTools (mini programs), DevEco Studio (HarmonyOS IDE), Obsidian, Strata, Xcode (the IDE only; `xcodebuild` keeps running), Android Studio, Chrome, OneDrive, DeepL, Typeless, Bionic, OpenCode, MiniMax Code, TextExpander, Llama, and every app whose name or bundle ID contains "baidu", "copilot" (or "coplit") or "jetbrains". It asks each app to quit first, then signals what is left. Never iTerm2, Terminal, Claude, Codex, Orca or Finder |
| `tools` | Stops Android and HarmonyOS emulators, `hdc`, watchman, `llama-server`, opencode, and Gradle, Kotlin, hvigor and Metro daemons |
| `simulators` | Shuts down every idle simulator, then boots the ones that were running again, at most two (`--max-sims`). A simulator is **active** while an `xcodebuild`, `xctest`, `simctl` or `axe` process names it; active ones are kept unless you name them in `--force-restart` |
| `lock` | Shows the lock; with `--reset-lock`, removes it |
| `finder` | Closes every Finder window, restarts Finder, closes the restored windows |
| `display` | Mirrors every display on the main one and sets the brightness to 0.01 (nearly black) |
| `system` | Turns on Reduce transparency |
| `terminal` | Hides every iTerm2 window (like Command-H). iTerm2 keeps running, so its sessions continue. This step runs last |

### Run it

1. Check that no session is debugging on a simulator: `bash scripts/free-ram/macos-simulators.sh list` (active ones show the process that uses them), the lock (`bash scripts/free-ram/macos-lock.sh status`), and the session list.
2. Preview: `bash scripts/Free-RAM.sh`
3. Apply: `bash scripts/Free-RAM.sh --yes`. Add `--reset-lock` only when no session is building or debugging.
4. Run it from a terminal that macOS allows to control other apps (Automation and Accessibility for Finder, System Events and iTerm2). From a Claude Code session, run it outside the command sandbox: inside it, quitting apps and AppleScript silently do nothing.
5. Tell the other sessions (macOS and Windows) that the simulators were restarted, so a session that waited can start its simulator debugging again. In Claude Code: `ListAgents`, then `SendMessage` to every session whose name starts with `mac` or `win`.

To undo the display changes:

```bash
swift scripts/free-ram/macos-display.swift unmirror
swift scripts/free-ram/macos-display.swift dim 1
```

To show iTerm2 again, click its Dock icon or press Command-Tab.

### Force-restart one simulator

```bash
bash scripts/free-ram/macos-simulators.sh force-restart <UDID>          # preview
bash scripts/free-ram/macos-simulators.sh force-restart <UDID> --yes    # act
bash scripts/Free-RAM.sh --yes --only simulators --force-restart <UDID> # the same, through the entry point
```

The script lists the processes that use the simulator (`xcodebuild`, `xctest`, `simctl`, `axe`), stops them (TERM, then KILL after 3 seconds), shuts the device down (`simctl shutdown`; if it does not finish, it kills that device's own `launchd_sim`), boots it and waits for `bootstatus`. It fails unless the device's `launchd_sim` is a new process afterwards. If a device still does not shut down, it prints the last resort, `killall -9 com.apple.CoreSimulator.CoreSimulatorService`, which stops **every** simulator; it never runs that itself.

### Options of `Free-RAM.sh`

| Option | Meaning |
| :-- | :-- |
| `--yes` | Act (default is a dry run) |
| `--keep-xcode` | Do not quit the Xcode app |
| `--keep <UDID,...>` | Leave these simulators running, untouched |
| `--restart <UDID,...>` | Boot these after the cleanup (default: the idle ones that were running) |
| `--force-restart <UDID,...>` | Restart these even while they are in use |
| `--max-sims <n>` | At most `n` simulators running afterwards (default 2) |
| `--only <steps>`, `--skip <steps>` | Comma list of the steps above |
| `--brightness <0..1>` | Display brightness (default 0.01) |
| `--reset-lock` | Also reset the shared lock |

### Rules and limits

- Never `xcrun simctl shutdown all` and never `pkill` by name: the Mac is shared. Simulators are addressed by UDID, processes by PID.
- A session that debugs a simulator without a running `xcodebuild`, `xctest`, `simctl` or `axe` (for example only Simulator.app) is not detected. Ask before you run.
- Quitting an app can lose unsaved work. Chrome tabs close.
- Brightness uses the private DisplayServices framework: the built-in display obeys; many external monitors do not. The script says which display it could not confirm; use the monitor's buttons there.
- Reduce transparency is a protected setting: without Full Disk Access for the terminal, the script prints the System Settings path instead.
- Messaging other sessions is not scripted; do it in Claude Code (`SendMessage`).

### Test record (2026-12-08, macOS 27, Xcode 27.2, iOS 27.2 simulator)

Every case ran outside the Claude Code command sandbox, on a throwaway simulator "FreeRAM Test (delete me)" (iPhone 18 Pro, iOS 27.2), deleted afterwards. The other sessions' simulators were not touched.

| Case | Result |
| :-- | :-- |
| `shellcheck -x` on every script, `swiftc -typecheck` on the display helper | Pass |
| `bash Free-RAM.sh` (dry run) | Listed 6 apps, 6 tool processes, 2 idle simulators to shut down and boot again, the free lock, Finder, 2 displays; changed nothing |
| `list` while `simctl spawn <UDID> log stream` was attached | The test device showed as `active` with that process; the other two as `idle` |
| `force-restart <UDID>` without `--yes`, holder attached | Printed the plan; the holder and the device unchanged |
| `force-restart <UDID> --yes`, holder attached | Holder stopped, `launchd_sim` 30191 to 31630, `bootstatus` OK, 21 s |
| The same while the device's `launchd_sim` was frozen (`kill -STOP`) and a holder was attached | The frozen process was gone, `launchd_sim` 31630 to 32641, `bootstatus` OK, 52 s |
| `Free-RAM.sh --yes --only simulators --force-restart <UDID> --keep <the other two> --max-sims 3`, holder attached | The other two kept; holder stopped, `launchd_sim` 32641 to 33661, 32 s |
| The owner's run: `Free-RAM.sh --yes --reset-lock` (2026-12-08), after `list` showed both booted simulators idle | Quit CleanMyMac, DeepL, Chrome, Llama, OpenCode, TextExpander (Obsidian, Xcode, Android Studio and the others were not running); stopped 2 Gradle daemons, watchman, `hdc`, 2 opencode processes (one needed KILL); shut down and booted again CB9BDA60 and 994F7E0D (2 running); both lock paths were free; Finder restarted with 0 windows; mirroring applied; built-in display 0.43 to 0.01, the external monitor not confirmed (use its buttons); Reduce transparency on; iTerm2 hidden and still running. Free pages 5.8 GB to 6.4 GB |
| The owner's second run: `Free-RAM.sh --yes --reset-lock` (2026-12-08, PR #68, after Strata was added) | Quit Android Studio and Strata; stopped the Android emulator (emulator-5554), 7 Gradle daemons, watchman and opencode; shut down the idle A0F45A7E, 994F7E0D and CC15DBDB and booted A0F45A7E again; kept A228E2AA, which a `simctl launch --console-pty` process was attached to (2 running); both lock paths were free; Finder restarted with 0 windows; mirroring applied; built-in display 0.47 to 0.01, the external monitor not confirmed; Reduce transparency on; iTerm2 hidden and still running. Free pages 0.2 GB to 9.3 GB |
| Then, on the owner's order, `macos-simulators.sh force-restart A228E2AA-DD5C-4415-8C09-25B0F87F11C0 --yes` while `simctl launch --console-pty` (pid 1532) was attached | Restarted: `launchd_sim` 68403 to 79642, Booted; the attached process ended, and `list` shows both simulators idle |
| `Free-RAM.sh --yes --keep-xcode --skip system,terminal,display --force-restart <throwaway UDID> --keep <every other booted one>`, then `macos-display.swift dim 0.1` (2027-01-01, a Claude Code session inside Orca), a settings app and a `simctl spawn <UDID> log stream` holder on the throwaway simulator, while other sessions ran `xcodebuild test` | Holder stopped, `launchd_sim` 49614 to 57934, Booted; no other simulator touched. Quit CleanMyMac, DeepL, Chrome, Llama, Obsidian, TextExpander (how each one quit was not printed then); watchman shut down; the lock was free. Finder restarted, but **closing its windows failed** and AppleScript to Finder got no answer (a later window count with a 15 s limit timed out, exit 142, with no authorization error; cause not known). So neither closing Finder windows nor quitting when asked was shown to work from this session. Built-in display 0.93 to 0.10, external not confirmed. A second `--only apps` run, after the script learned to print how an app quit: DeepL and TextExpander **did not quit when asked** and got TERM |

## Windows

Start with [`Free-RAM.ps1`](../scripts/Free-RAM.ps1) in [`scripts/`](../scripts/). The scripts it uses live in [`scripts/free-ram/`](../scripts/free-ram/), next to the macOS ones. Run every command from the repository root in PowerShell.

| Script | What it does |
| :-- | :-- |
| [`Free-RAM.ps1`](../scripts/Free-RAM.ps1) | The entry point. Passes all its options to the main script |
| [`free-ram-windows.ps1`](../scripts/free-ram/free-ram-windows.ps1) | The main script. Quits Bionic and `llama-server`, Obsidian, Android Studio, Chrome, Edge, TextExpander, OpenCode, MiniMax Code, Strata, every app whose name or path has "baidu", "copilot" or "jetbrains", and OneDrive; closes all File Explorer windows and restarts Explorer. When the shared lock allows it, also quits WeChat DevTools and WeChat mini programs, watchman and the Gradle / Kotlin daemons, shuts down idle emulators, and resets the lock. Can then restart the emulators you need |
| [`restart-emulator-windows.ps1`](../scripts/free-ram/restart-emulator-windows.ps1) | Forces a restart of one Android or HarmonyOS emulator, also when it is busy, hung or blocked by a stale lock, and waits until it has booted |
| [`windows-display.ps1`](../scripts/free-ram/windows-display.ps1) | Dims every display to nearly black (DDC/CI for external monitors, WMI for laptop panels), and restores it |
| [`move-to-d-windows.ps1`](../scripts/free-ram/move-to-d-windows.ps1) | Frees disk space on C:. Moves the Ollama models (`OLLAMA_MODELS`, default `C:\ollama-models`), LM Studio (`~\.lmstudio`), Downloads, Chrome's cache folders (never the profile), the Android folder `~\.android`, the Gradle home `~\.gradle` and `~\.claude-mem\backups` to `D:\CMoved`, and leaves a junction at each old path. `-Folder <path>...` moves any other folder you name With `-OneDrive`, also moves every OneDrive for Business folder except `Documents\GitHub` to `D:\OneDrive-moved` |
| [`find-cold-files-windows.ps1`](../scripts/free-ram/find-cold-files-windows.ps1) | Read-only report of what on C: is worth moving: folders and big files not used for 14 days or more, and duplicate big files (same size, same first and last MB, same SHA-256). It changes nothing and prints the `move-to-d-windows.ps1 -Folder` command for the cold folders |

### Run it

1. Check that no session is debugging on an emulator: read the shared lock (`Get-Content C:\w\heavy.lock\owner`) and ask in the session list. A lock that appears or changes means someone is working **now**, even if you checked a few minutes ago.
2. Preview: `powershell -ExecutionPolicy Bypass -File .\scripts\Free-RAM.ps1`
3. Apply: add `-Yes`. Add `-Force` only when you are sure that the lock's owner is not debugging.
4. To restart the emulators your task needs in the same run, add for example `-RestartAvd <AVD name> -Port 5556 -Headless -ReadOnly -RestartHarmony "<instance name>"`. List the names with `emulator -list-avds` and DevEco's `Emulator.exe -list`.
5. Add `-Dim` to darken the displays, or run `windows-display.ps1 -Yes`. To **restore**, run `powershell -ExecutionPolicy Bypass -File .\scripts\free-ram\windows-display.ps1 -Restore -Yes`. Keep this line at hand before you dim: the screen will be dark.
6. To free disk space on C: as well, add `-FreeDisk` (and `-OneDrive` for the OneDrive folders). Preview it first without `-Yes`.
7. Tell the other sessions (Windows and macOS) that the emulators were restarted, so a session that waited can start its emulator debugging again.

### Free disk space on C:

`-FreeDisk` also quits Ollama and LM Studio, then runs `move-to-d-windows.ps1` after the apps and Explorer windows are closed. You can run it alone too:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\free-ram\move-to-d-windows.ps1            # preview
powershell -ExecutionPolicy Bypass -File .\scripts\free-ram\move-to-d-windows.ps1 -Yes       # models, Downloads, Chrome caches
powershell -ExecutionPolicy Bypass -File .\scripts\free-ram\move-to-d-windows.ps1 -OneDrive -Yes
```

How each folder moves: `robocopy /MOVE` to the target, check that the target has the same file count and bytes, then delete the empty source and make a junction there. Programs keep using the old path (`OLLAMA_MODELS=C:\ollama-models` still works). A folder is **skipped** when its program is running, when it is already a junction, when it contains a junction, when the target already holds files, or when the target drive lacks space. On a mismatch no junction is made and both halves stay for a check by hand.

**OneDrive warning.** OneDrive does not follow junctions. The next time it runs, it treats each moved folder as deleted and removes it from the cloud (to its recycle bin, kept 93 days); the files themselves are safe on D:. Folders that still hold cloud-only files are skipped: start OneDrive, download them (right-click, "Always keep on this device"), quit OneDrive, and run again. OneDrive marks its own folders as reparse points, so the script recognises a moved folder by its link type (`Junction`), not by that attribute.

**Cold and duplicate files.** `find-cold-files-windows.ps1` scans the user profile, `C:\w` and `C:\cylbuild` (`-Root` changes that; `-Days`, `-MinFolderGB`, `-MinFileMB`, `-DupMinMB`, `-Top` and `-Out <file>` tune it). "Used" is the newest of write and access time below a folder, so it only lists a folder whose whole content is cold, never one with a recent file inside. Windows, installed programs, sign-in keys, `.claude`, Temp and `AppData\Local\Microsoft` are never listed. Duplicates are only reported: delete or move the extra copies yourself, and keep the one a program still opens (build outputs of git worktrees are the usual case).

**Big folders that programs hold open (`.android`, `.gradle`).** The script skips `.android` while an emulator or adb runs, and `.gradle` while a Gradle or Kotlin daemon runs. To keep the shared lock short, copy the folder first while the programs run, then stop them and finish with `-Sync`:

```powershell
robocopy "$HOME\.gradle" D:\CMoved\gradle /E /MT:8 /COPY:DAT /DCOPY:DAT /R:1 /W:1 /NP /NDL      # while you work
# take the shared lock, stop the emulators and run gradle --stop, then:
powershell -ExecutionPolicy Bypass -File .\scripts\free-ram\move-to-d-windows.ps1 -Sync -Yes
```

`-Sync` finishes the copy with `robocopy /MIR`, so the target becomes an exact mirror of the source (extra files there are deleted); use it only for a target you pre-copied. The junction is on C: (NTFS) and may point to an exFAT drive: only a link created **on** the exFAT drive does not work. Many small files on a USB drive make Gradle builds and emulator boots slower than on the internal disk; undo the move for the folder you need fast.

To undo one folder: delete the junction (`cmd /c rmdir "<old path>"`, which does not touch the target), then `robocopy "<target>" "<old path>" /E /MOVE`.

### Force-restart one emulator

```powershell
# Android. Add -Headless and -ReadOnly for an unattended run.
powershell -ExecutionPolicy Bypass -File .\scripts\free-ram\restart-emulator-windows.ps1 -Avd <AVD name> -Port 5556 -Yes
# HarmonyOS
powershell -ExecutionPolicy Bypass -File .\scripts\free-ram\restart-emulator-windows.ps1 -Harmony "<instance name>" -Yes
```

The script asks the emulator to quit, force-stops its process tree, restarts the `adb` or `hdc` server (this disconnects sessions that still hold the old emulator, and all other `adb` or `hdc` clients on this computer), deletes stale `*.lock` files of that AVD, starts the emulator and waits for the boot flag. It fails if any old process survives. Without `-Force` it refuses while another session holds the shared lock.

### Options of `Free-RAM.ps1`

| Option | Meaning |
| :-- | :-- |
| `-Yes` | Act (default is a dry run) |
| `-Force` | Ignore another session's lock: stop emulators, DevTools and Gradle anyway, and reset the lock |
| `-Keep <serial, AVD or instance>` | Do not shut this emulator down |
| `-RestartAvd`, `-Port`, `-Headless`, `-ReadOnly` | Restart this Android emulator afterwards |
| `-RestartHarmony <instance>` | Restart this HarmonyOS emulator afterwards |
| `-Dim` | Dim the displays at the end |
| `-FreeDisk` | Quit Ollama and LM Studio, and move LLM models, Downloads and Chrome caches from C: to `D:\CMoved` with junctions |
| `-OneDrive` | With `-FreeDisk`: also move the OneDrive folders except `Documents\GitHub` (they stop syncing) |
| `-Sdk`, `-DevEco`, `-LockPath` | Android SDK (default `ANDROID_HOME`), DevEco Studio folder, shared lock folder (default `C:\w\heavy.lock`) |

### Rules and limits

- An emulator counts as **in use** while another session holds the shared lock. The scripts cannot see a session that debugs without taking the lock.
- A lock folder with no `owner` file also counts as held: a session may have just created it. If you take the lock by hand, write the `owner` file right after you create the folder.
- "Quit" means: ask the window to close, wait 5 seconds, then force the process to stop. **Unsaved work in a quit app can be lost.** Browser tabs close.
- Never stopped: the running script and its parent processes, terminals, agent sessions, Node, the shared WebView2 runtime and DevEco Studio.
- The script closes Bionic before `llama-server`: Bionic starts it, so it would come back. `llama-server` can need a few more seconds to exit; the script checks again at the end.
- With OneDrive closed, files that exist only online cannot be opened until you start it again.
- A monitor without DDC/CI cannot be dimmed by software; the script says so. Use its buttons.
- Run PowerShell as administrator if a process "could not be stopped".
- The scripts are plain ASCII on purpose, so Windows PowerShell 5.1 reads them correctly.
- Messaging other sessions is not scripted; do it in Claude Code (`SendMessage`).

### Test record (2026-11-30, Windows 11)

| Case | Result |
| :-- | :-- |
| Dry run while another session held the lock, without `-Force` | Emulators, DevTools, Gradle and the lock left alone |
| Apply without `-Force` while another session held the lock | Apps and `llama-server` closed; free RAM 9.2 GB to 41.9 GB; the active HarmonyOS emulator and the lock untouched |
| Android: stale `multiinstance.lock`, no emulator running | Lock deleted, emulator booted |
| Android: `adb shell` and `logcat` attached | Old processes gone, both clients disconnected, new processes booted |
| Android: emulator process suspended (hung), lock owned by another session | Without `-Force`: refused (exit 3), processes unchanged. With `-Force`: restarted and booted |
| HarmonyOS: `hdc shell` attached | Old process gone, client disconnected, new process booted |
| Display | Dimmed 66 to 0, restored to 66 |
| Root script, dry run with `-Keep`, `-Dim`, `-RestartAvd` and other options | All options reached the main script; nothing changed |
| Cleanup run on the shared lock, without `-Force`, lock free | Closed WeChat DevTools (7 processes), stopped 3 Gradle / Kotlin processes, restarted Explorer, restarted the HarmonyOS emulator (PID 28316 to 33460), released the lock; free RAM 34 GB to 43.5 GB. The Android restart **failed**: the old emulator still held the log file, so the new one did not start. Fixed afterwards |
| Android restart after that fix, run 1: no emulator running | Booted |
| Run 2: restart the emulator that run 1 started, with `adb shell` attached | The shell ended, no old process survived, `sys.boot_completed` was 1, the lock was released |
| Root `Free-RAM.ps1`, real run on `master` `5a4e1f9` (2026-12-09), lock free, without `-Force`, after the two sessions that were busy answered "go" | Dry run first, then `-Yes`: stopped 9 Gradle / Kotlin processes, shut down the Android emulators `CYL_Second_API_37` and `Medium_Phone_API_37.0`, restarted Explorer, released the lock; free RAM 21.9 GB to 42.1 GB. One warning ("PID 14192 could not be terminated", the emulator's `qemu` child); 5 seconds later no emulator process was left. The HarmonyOS emulator was not running (C: was too full to start it). No emulator restarted (none was asked for) |

The restart cases from the stale lock to the HarmonyOS `hdc shell` case used a separate test lock (`-LockPath`), so the shared lock of a working session was not changed. The cleanup run and the two runs after the fix used the shared lock while it was free.

Problems found and fixed: the boot check failed when `adb` printed nothing; a started emulator kept the caller's output pipe open, so a piped run did not return; a single emulator process counted as zero in Windows PowerShell 5.1, so it was not stopped; taking the lock could overwrite a lock created a moment earlier; all starts shared one log file, which an exiting emulator could still hold (each start now has its own log, and the script fails after 20 seconds if no emulator process exists); and a lock folder without an `owner` file made the script crash.

## Task: free RAM and restart emulators (recorded 2026-11-30)

The owner's request, in English. When asking, the owner stated that no emulator was being debugged.

1. Quit: the WeChat mini program, the HarmonyOS emulator, the React Native watchman, Gradle, Obsidian, Android Studio, the Android emulator, Chrome, all Finder / File Explorer windows, apps with "baidu", OneDrive, apps with "Copilot", apps with "jetbrains", Bionic, OpenCode, MiniMax Code, TextExpander and `llama-server`.
2. Shut down or suspend inactive emulators. Inactive means that no session is using it for debugging.
3. Lower the brightness of every display to nearly black.
4. Reset the emulator lock.
5. Windows part: quit Obsidian, Android Studio, Chrome and Edge, restart File Explorer and close all its windows, shut down inactive emulators, and restart the emulator that the current task needs.
6. When done, send every Windows and macOS session: "The emulators were restarted. If you were waiting for an emulator, you can start emulator debugging again."

To run it on Windows, follow the [Windows](#windows) section above; on macOS, follow the [macOS](#macos) section.

## Task: free RAM and restart simulators on macOS (recorded 2026-12-08)

The owner's request, in English. When asking, the owner stated that no simulator was being debugged.

1. Quit: WeChat DevTools (mini programs), the HarmonyOS emulator, the React Native watchman, Gradle, Obsidian, Strata, Android Studio, the Android emulator, Chrome, all Finder windows, apps with "baidu", OneDrive, DeepL, Typeless, apps with "Copilot", apps with "jetbrains", Bionic, OpenCode, MiniMax Code, TextExpander and `llama-server`.
2. Shut down or suspend inactive simulators. Inactive means that no session is using it for debugging.
3. Lower the brightness of every display to nearly black, and reset the simulator lock.
4. macOS part: quit CleanMyMac, WeChat DevTools and the HarmonyOS IDE, the HarmonyOS emulator, Gradle, Obsidian, Xcode, Android Studio, the Android emulator and Chrome; restart Finder and close all its windows; shut down inactive simulators; restart the iOS simulators and keep at most two; mirror all displays; reduce transparency; hide every iTerm2 window and keep iTerm2 running.
5. When done, send every Windows and macOS session: "The simulators were restarted. If you were waiting for a simulator, you can start simulator debugging again."

On macOS this is `bash scripts/Free-RAM.sh --yes --reset-lock`, then step 5 by hand ([macOS](#macos)).
