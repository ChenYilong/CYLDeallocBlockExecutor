# Free RAM on Windows before emulator debugging: quit heavy apps and background services, restart
# File Explorer, shut down idle emulators, reset the shared emulator lock, and optionally restart
# the emulator you need. Dry run by default; pass -Yes to act.
#
# Usage: free-ram-windows.ps1 [-Yes] [-Force] [-Keep <serial|AVD|instance>]...
#          [-RestartAvd <name> [-Port 5554] [-Headless] [-ReadOnly]] [-RestartHarmony <name>] [-Dim]
#          [-FreeDisk [-OneDrive]]
#
# -Force means: you checked that nobody is debugging, so ignore the shared lock.
# -FreeDisk also quits Ollama and LM Studio and runs move-to-d-windows.ps1: LLM models, Downloads and
# Chrome caches move to D: with a junction left on C:. -OneDrive adds the OneDrive folders (not Documents\GitHub).
# See docs/Free-RAM.md. This file stays plain ASCII for Windows PowerShell 5.1.
# Entry point: ..\Free-RAM.ps1
[CmdletBinding()]
param(
    [switch]$Yes,
    [switch]$Force,
    [string[]]$Keep = @(),
    [string]$RestartAvd,
    [ValidateRange(5554, 5682)][int]$Port = 5554,
    [switch]$Headless,
    [switch]$ReadOnly,
    [string]$RestartHarmony,
    [switch]$Dim,
    [switch]$FreeDisk,
    [switch]$OneDrive,
    [string]$Sdk = $(if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\Sdk" }),
    [string]$DevEco = "$env:ProgramFiles\Huawei\DevEco Studio",
    [string]$LockPath = 'C:\w\heavy.lock'
)
$ErrorActionPreference = 'Stop'

# Console text only: Write-Host, so it never becomes part of a function's return value.
function Show-Line([string]$Text) { Write-Host $Text }

function Get-FreeGB { [Math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB, 1) }

function Invoke-Step([string]$What, [scriptblock]$Action) {
    if (-not $Yes) { Show-Line "[dry-run] $What"; return }
    Show-Line "+ $What"
    try { & $Action | Out-Null } catch { Show-Line "  warning: $($_.Exception.Message)" }
}

# Never stopped, whatever a keyword matches: this script and its parents, terminals, agent sessions,
# Node, the shared WebView2 runtime and DevEco Studio (one of its helpers is published by JetBrains).
$protectedIds = New-Object System.Collections.Generic.HashSet[int]
$walk = Get-CimInstance Win32_Process -Filter "ProcessId=$PID"
while ($walk -and $protectedIds.Add([int]$walk.ProcessId)) { $walk = Get-CimInstance Win32_Process -Filter "ProcessId=$($walk.ParentProcessId)" }
$protectedNames = @('claude', 'pwsh', 'powershell', 'cmd', 'bash', 'sh', 'conhost', 'WindowsTerminal', 'OpenConsole', 'node', 'msedgewebview2', 'explorer', 'devecostudio64')

function Get-Target([scriptblock]$Match) {
    @(Get-Process | Where-Object $Match | Where-Object {
            -not $protectedIds.Contains($_.Id) -and
            $protectedNames -notcontains $_.ProcessName -and
            -not ([string]$_.Path).StartsWith("$DevEco\", [StringComparison]::OrdinalIgnoreCase)
        })
}

# Ask windows to close, wait, then force the rest.
function Close-App([string]$Label, [scriptblock]$Match) {
    $found = Get-Target $Match
    if ($found.Count -eq 0) { Show-Line "  not running: $Label"; return }
    $names = ($found | Group-Object ProcessName | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', '
    Invoke-Step "close $Label ($names)" {
        $asked = $false
        foreach ($p in $found) { if ($p.MainWindowHandle -ne 0) { $asked = $p.CloseMainWindow() -or $asked } }
        if ($asked) { Start-Sleep -Seconds 5 }
        foreach ($p in (Get-Target $Match)) {
            try { Stop-Process -Id $p.Id -Force -ErrorAction Stop }
            catch { if (Get-Process -Id $p.Id -ErrorAction SilentlyContinue) { Show-Line "  could not stop $($p.ProcessName) ($($p.Id)): $($_.Exception.Message)" } }
        }
        Start-Sleep -Seconds 1
        $left = Get-Target $Match
        if ($left.Count) { Show-Line "  still running: $(($left.ProcessName | Sort-Object -Unique) -join ', ')" }
    }
}

Show-Line "Free RAM before: $(Get-FreeGB) GB"

# --- Shared emulator lock: take it first, so a waiting session cannot start a build half way through.
$owner = 'free-ram-windows'
$lockFile = Join-Path $LockPath 'owner'
$lockedByOther = $false
$tookLock = $false
if (Test-Path -LiteralPath $LockPath) {
    $held = "$(Get-Content -LiteralPath $lockFile -Raw -ErrorAction SilentlyContinue)".Trim() # empty when there is no owner file
    Show-Line "Shared lock is held by: $held"
    if (-not $Force) { $lockedByOther = $true; Show-Line 'Without -Force: emulators, WeChat DevTools, Gradle and the lock are left alone.' }
}
if (-not $lockedByOther) {
    if (-not $Yes) { Show-Line "[dry-run] reset the shared emulator lock and hold it while this script runs ($LockPath)" }
    else {
        Show-Line "+ reset the shared emulator lock and hold it while this script runs ($LockPath)"
        $parent = Split-Path $LockPath
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force $parent | Out-Null }
        try {
            # Without -Force this fails if the folder exists, so a session that took the lock a moment ago keeps it.
            New-Item -ItemType Directory $LockPath -Force:$Force -ErrorAction Stop | Out-Null
            Set-Content -LiteralPath $lockFile -Value "$owner, $(Get-Date -Format s)"
            $tookLock = $true
        }
        catch {
            $lockedByOther = $true
            Show-Line "  could not take the lock, treating it as held by another session: $($_.Exception.Message)"
        }
    }
}

try {
    # --- Bionic first: it is the parent of llama-server and would start it again.
    Close-App 'Bionic' { $_.ProcessName -eq 'Bionic' }
    Close-App 'llama-server' { $_.ProcessName -eq 'llama-server' }

    Close-App 'Obsidian' { $_.ProcessName -eq 'Obsidian' }
    Close-App 'Android Studio' { $_.ProcessName -in @('studio64', 'studio') }
    Close-App 'Google Chrome' { $_.ProcessName -eq 'chrome' }
    Close-App 'Microsoft Edge' { $_.ProcessName -eq 'msedge' }
    Close-App 'TextExpander' { [string]$_.Path -like '*\TextExpander\*' }
    Close-App 'OpenCode' { $_.ProcessName -like 'opencode*' }
    Close-App 'MiniMax Code' { $_.ProcessName -like 'MiniMax*' }
    # Strata installs per user (strata-desktop.exe in %USERPROFILE%\Strata); match the name and the folder.
    Close-App 'Strata' { $_.ProcessName -like 'strata*' -or [string]$_.Path -like '*\Strata\*' }
    # Keyword apps are matched by process name and program path, never by command line.
    Close-App 'apps with "baidu"' { "$($_.ProcessName) $($_.Path)" -match 'baidu' }
    Close-App 'apps with "copilot"' { "$($_.ProcessName) $($_.Path)" -match 'copilot' }
    Close-App 'apps with "jetbrains"' { "$($_.ProcessName) $($_.Path)" -match 'jetbrains' }
    if ($FreeDisk) {
        # Their model folders move to D:; a running server would hold the files open.
        Close-App 'Ollama' { $_.ProcessName -in @('ollama', 'ollama app') }
        Close-App 'LM Studio' { $_.ProcessName -in @('LM Studio', 'lms') }
    }

    $oneDrive = Get-Process OneDrive -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($oneDrive -and $oneDrive.Path) {
        Invoke-Step 'close OneDrive (its own /shutdown command)' { Start-Process -FilePath $oneDrive.Path -ArgumentList '/shutdown'; Start-Sleep -Seconds 6 }
    }
    else { Show-Line '  not running: OneDrive' }

    if (-not $lockedByOther) {
        # --- WeChat DevTools and the WeChat mini program runtime (the chat app itself stays open).
        $devToolsName = -join [char[]](0x5FAE, 0x4FE1, 0x5F00, 0x53D1, 0x8005, 0x5DE5, 0x5177)
        Close-App 'WeChat DevTools and mini programs' { $_.ProcessName -eq $devToolsName -or $_.ProcessName -match '^(wechatdevtools|wechatwebdevtools|WeChatAppEx)$' }

        # --- watchman and the Gradle / Kotlin build daemons. Other Java programs are not touched.
        Close-App 'watchman' { $_.ProcessName -eq 'watchman' }
        $daemons = @(Get-CimInstance Win32_Process -Filter "Name='java.exe'" | Where-Object { [string]$_.CommandLine -match 'GradleDaemon|KotlinCompileDaemon|GradleWrapperMain|org\.gradle\.appname' })
        if ($daemons.Count) {
            Invoke-Step "stop $($daemons.Count) Gradle / Kotlin process(es): $($daemons.ProcessId -join ', ')" {
                foreach ($d in $daemons) { Stop-Process -Id $d.ProcessId -Force -ErrorAction SilentlyContinue }
            }
        }
        else { Show-Line '  not running: Gradle daemons' }

        # --- Idle emulators: every running one that -Keep does not name.
        $adb = Join-Path $Sdk 'platform-tools\adb.exe'
        $android = @(Get-CimInstance Win32_Process | Where-Object { $_.Name -match '^(emulator|qemu-system-.*)\.exe$' -and [string]$_.CommandLine -match '(-avd\s+|\s@)' })
        $groups = @{}
        foreach ($p in $android) {
            $line = [string]$p.CommandLine
            if ($line -match '(?:-avd\s+|\s@)"?([^\s"]+)') {
                $name = $Matches[1]
                if (-not $groups.ContainsKey($name)) { $groups[$name] = @{ Ids = @(); Serial = $null } }
                $groups[$name].Ids += $p.ProcessId
                if ($line -match '-port\s+(\d+)') { $groups[$name].Serial = "emulator-$($Matches[1])" }
            }
        }
        if ($groups.Count -eq 0) { Show-Line '  not running: Android emulators' }
        foreach ($name in @($groups.Keys)) {
            $g = $groups[$name]
            if ($Keep -contains $name -or ($g.Serial -and $Keep -contains $g.Serial)) { Show-Line "  keep Android emulator: $name"; continue }
            if ($name -eq $RestartAvd) { continue }
            Invoke-Step "shut down idle Android emulator $name (PIDs $($g.Ids -join ', '))" {
                if ($g.Serial -and (Test-Path -LiteralPath $adb)) { Start-Process -FilePath $adb -ArgumentList @('-s', $g.Serial, 'emu', 'kill') -WindowStyle Hidden; Start-Sleep -Seconds 5 }
                foreach ($id in $g.Ids) { if (Get-Process -Id $id -ErrorAction SilentlyContinue) { & "$env:SystemRoot\System32\taskkill.exe" /PID $id /T /F *> $null } }
            }
        }

        $harmonyRoot = "$DevEco\tools\emulator\"
        $harmony = @(Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($harmonyRoot, [StringComparison]::OrdinalIgnoreCase) })
        $keptIds = @()
        foreach ($p in $harmony) {
            $name = if ([string]$p.CommandLine -match '-hvd\s+(?:"([^"]+)"|(\S+))') { "$($Matches[1])$($Matches[2])" } else { '' }
            if ($name -and ($Keep -contains $name -or $name -eq $RestartHarmony)) { Show-Line "  keep HarmonyOS emulator: $name"; $keptIds += $p.ProcessId }
        }
        foreach ($p in $harmony) {
            # Helpers have no -hvd argument: a helper of a kept emulator stays with it.
            if ($keptIds -contains $p.ProcessId -or $keptIds -contains $p.ParentProcessId) { continue }
            $name = if ([string]$p.CommandLine -match '-hvd\s+(?:"([^"]+)"|(\S+))') { "$($Matches[1])$($Matches[2])" } else { '' }
            Invoke-Step "shut down idle HarmonyOS emulator process $($p.ProcessId) $name" {
                if (Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue) { & "$env:SystemRoot\System32\taskkill.exe" /PID $p.ProcessId /T /F *> $null }
            }
        }
        if ($harmony.Count -eq 0) { Show-Line '  not running: HarmonyOS emulators' }
    }

    # --- File Explorer: close its windows, then restart the shell.
    Invoke-Step 'close all File Explorer windows and restart Explorer' {
        $shell = New-Object -ComObject Shell.Application
        foreach ($window in @($shell.Windows())) { try { $window.Quit() } catch { Write-Verbose "Explorer window already closing (the restart below ends it): $($_.Exception.Message)" } }
        Start-Sleep -Seconds 2
        Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
        Start-Sleep -Seconds 6
        if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    }

    # --- Disk space: after the apps and Explorer windows are closed, so no folder is held open.
    if ($FreeDisk) {
        $m = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'move-to-d-windows.ps1'))
        if ($Yes) { $m += '-Yes' }
        if ($OneDrive) { $m += '-OneDrive' }
        & powershell.exe @m
        if ($LASTEXITCODE) { Show-Line "Disk move failed (exit $LASTEXITCODE)." }
    }

    # --- Restart the emulator(s) this task needs.
    $restart = Join-Path $PSScriptRoot 'restart-emulator-windows.ps1'
    $common = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $restart, '-NoLock', '-Sdk', $Sdk, '-DevEco', $DevEco)
    if ($Yes) { $common += '-Yes' }
    if ($lockedByOther -and ($RestartAvd -or $RestartHarmony)) { Show-Line 'Not restarting emulators: the lock is held by another session.' }
    else {
        if ($RestartAvd) {
            $a = $common + @('-Avd', $RestartAvd, '-Port', "$Port")
            if ($Headless) { $a += '-Headless' }
            if ($ReadOnly) { $a += '-ReadOnly' }
            & powershell.exe @a
            if ($LASTEXITCODE) { Show-Line "Android restart failed (exit $LASTEXITCODE)." }
        }
        if ($RestartHarmony) {
            & powershell.exe @($common + @('-Harmony', "`"$RestartHarmony`""))
            if ($LASTEXITCODE) { Show-Line "HarmonyOS restart failed (exit $LASTEXITCODE)." }
        }
    }

    if ($Dim) {
        $d = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'windows-display.ps1'))
        if ($Yes) { $d += '-Yes' }
        & powershell.exe @d
    }

    if ($Yes) {
        Start-Sleep -Seconds 8
        if (Get-Process llama-server -ErrorAction SilentlyContinue) { Show-Line 'WARNING: llama-server started again. Quit the program that launches it.' }
        else { Show-Line 'llama-server: not running.' }
    }
}
finally {
    if ($tookLock -and ([string](Get-Content -LiteralPath $lockFile -Raw -ErrorAction SilentlyContinue)) -like "$owner*") {
        Remove-Item -LiteralPath $lockFile
        [IO.Directory]::Delete($LockPath) # not recursive: fails if anything else is inside
        Show-Line 'Shared emulator lock released: it is free now.'
    }
}

Show-Line "Free RAM now: $(Get-FreeGB) GB"
if (-not $Yes) { Show-Line 'Dry run: nothing was changed. Add -Yes to act.' }
else { Show-Line 'Next: tell the other sessions (Windows and macOS) that the emulators were restarted.' }
