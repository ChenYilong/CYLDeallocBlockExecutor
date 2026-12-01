# Free RAM before simulator debugging

Scripts that quit heavy apps, shut down idle simulators and quiet the displays, so a simulator run has memory to spare.
Run them by hand. Every script is a **dry run unless you pass `--yes`**, so read the output first.

## macOS

Scripts live in [`scripts/free-ram/`](../scripts/free-ram/):

| Script | What it does |
| :-- | :-- |
| [`free-ram-macos.sh`](../scripts/free-ram/free-ram-macos.sh) | Quits WeChat DevTools, DevEco Studio, Obsidian, Android Studio, Chrome, TextExpander, CleanMyMac, bionic, opencode, minimax; stops emulators (Android, HarmonyOS), watchman and Gradle daemons; restarts Finder (closes all its windows); shuts down idle simulators |
| [`macos-display.sh`](../scripts/free-ram/macos-display.sh) | Dims displays, shows how to mirror two displays, reduces transparency, hides iTerm2 (it keeps running) |

### Run it

1. Check that no session is debugging on a simulator (ask in the session list). A simulator that a running `xcodebuild` / `xctest` names is kept automatically.
2. From the repository root, preview: `bash scripts/free-ram/free-ram-macos.sh`
3. Apply: `bash scripts/free-ram/free-ram-macos.sh --yes`
4. Display part, from a normal Terminal (macOS asks for Automation permission): `bash scripts/free-ram/macos-display.sh --yes`
5. Tell the other sessions (Mac and Windows) that the simulators were restarted, so a session that waited can start its simulator debugging again.

### Options of `free-ram-macos.sh`

| Option | Meaning |
| :-- | :-- |
| `--yes` | Act (default is a dry run) |
| `--keep <UDID>` | Keep this simulator booted (repeatable) |
| `--max-sims <n>` | Keep at most `n` simulators booted (default 2) |
| `--with-xcode` | Also quit the Xcode app (off by default; builds in progress would die) |

### Rules and limits

- Never `xcrun simctl shutdown all`: the Mac is shared; scripts shut down by UDID only.
- Apps get a normal quit signal (`killall`), so they can save state. Unsaved work in a quit app is your responsibility.
- Brightness needs `brew install brightness`; mirroring needs `brew install displayplacer` or System Settings > Displays. Without them the script prints the manual step.
- `reduceTransparency` may need a logout to apply fully.
- iTerm2 is hidden, not quit: running sessions (including Claude sessions) continue.
- Messaging other sessions is not scripted; do it in Claude Code (`SendMessage`).

## Windows

Start with [`Free-RAM.ps1`](../Free-RAM.ps1) in the repository root. The scripts it uses live in [`scripts/free-ram/`](../scripts/free-ram/), next to the macOS ones. Run every command from the repository root in PowerShell.

| Script | What it does |
| :-- | :-- |
| [`Free-RAM.ps1`](../Free-RAM.ps1) | The entry point. Passes all its options to the main script |
| [`free-ram-windows.ps1`](../scripts/free-ram/free-ram-windows.ps1) | The main script. Quits Bionic and `llama-server`, Obsidian, Android Studio, Chrome, Edge, TextExpander, OpenCode, MiniMax Code, every app whose name or path has "baidu", "copilot" or "jetbrains", and OneDrive; closes all File Explorer windows and restarts Explorer. When the shared lock allows it, also quits WeChat DevTools and WeChat mini programs, watchman and the Gradle / Kotlin daemons, shuts down idle emulators, and resets the lock. Can then restart the emulators you need |
| [`restart-emulator-windows.ps1`](../scripts/free-ram/restart-emulator-windows.ps1) | Forces a restart of one Android or HarmonyOS emulator, also when it is busy, hung or blocked by a stale lock, and waits until it has booted |
| [`windows-display.ps1`](../scripts/free-ram/windows-display.ps1) | Dims every display to nearly black (DDC/CI for external monitors, WMI for laptop panels), and restores it |

### Run it

1. Check that no session is debugging on an emulator: read the shared lock (`Get-Content C:\w\heavy.lock\owner`) and ask in the session list. A lock that appears or changes means someone is working **now**, even if you checked a few minutes ago.
2. Preview: `powershell -ExecutionPolicy Bypass -File .\Free-RAM.ps1`
3. Apply: add `-Yes`. Add `-Force` only when you are sure that the lock's owner is not debugging.
4. To restart the emulators your task needs in the same run, add for example `-RestartAvd <AVD name> -Port 5556 -Headless -ReadOnly -RestartHarmony "<instance name>"`. List the names with `emulator -list-avds` and DevEco's `Emulator.exe -list`.
5. Add `-Dim` to darken the displays, or run `windows-display.ps1 -Yes`. To **restore**, run `powershell -ExecutionPolicy Bypass -File .\scripts\free-ram\windows-display.ps1 -Restore -Yes`. Keep this line at hand before you dim: the screen will be dark.
6. Tell the other sessions (Windows and macOS) that the emulators were restarted, so a session that waited can start its emulator debugging again.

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
