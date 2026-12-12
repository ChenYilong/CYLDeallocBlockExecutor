# Force a restart of one Android or HarmonyOS emulator on Windows, even when it is busy, hung,
# or blocked by a stale lock. Dry run by default; pass -Yes to act.
#
# Android:    restart-emulator-windows.ps1 -Avd <name> [-Port 5554] [-Headless] [-ReadOnly] [-Yes] [-Force]
# HarmonyOS:  restart-emulator-windows.ps1 -Harmony "<instance name>" [-Yes] [-Force]
#
# See docs/Free-RAM.md. This file stays plain ASCII for Windows PowerShell 5.1.
[CmdletBinding()]
param(
    [string]$Avd,
    [string]$Harmony,
    [ValidateRange(5554, 5682)][int]$Port = 5554,
    [switch]$Headless,
    [switch]$ReadOnly,
    [switch]$Yes,
    [switch]$Force,
    [switch]$NoLock,
    [string]$Sdk = $(if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\Sdk" }),
    [string]$DevEco = "$env:ProgramFiles\Huawei\DevEco Studio",
    [string]$LockPath = 'C:\w\heavy.lock',
    [int]$BootTimeoutSeconds = 300
)
$ErrorActionPreference = 'Stop'
# Console text only: Write-Host, so it never becomes part of a function's return value.
function Show-Line([string]$Text) { Write-Host $Text }
if ([bool]$Avd -eq [bool]$Harmony) { Show-Line 'Pass exactly one of -Avd <name> or -Harmony <name>.'; exit 2 }

function Invoke-Step([string]$What, [scriptblock]$Action) {
    if (-not $Yes) { Show-Line "[dry-run] $What"; return }
    Show-Line "+ $What"
    try { & $Action | Out-Null } catch { Show-Line "  warning: $($_.Exception.Message)" }
}

# Runs a console tool and returns its text. A failure or a message on stderr is not an error here.
function Get-ToolText([string]$Exe, [string[]]$ArgumentList, [int]$TimeoutSeconds = 20) {
    $out = [IO.Path]::GetTempFileName(); $err = [IO.Path]::GetTempFileName()
    try {
        $p = Start-Process -FilePath $Exe -ArgumentList $ArgumentList -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
        if (-not $p.WaitForExit($TimeoutSeconds * 1000)) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; return '' }
        return "$(Get-Content -LiteralPath $out -Raw)" # always a string, also when the tool printed nothing
    }
    finally { Remove-Item -LiteralPath $out, $err -ErrorAction SilentlyContinue }
}

# A server that keeps running must not inherit this console's output handles: a caller that pipes the
# output would then wait until the server exits. Start-Process without redirection does not pass them on.
function Start-Server([string]$Exe, [string]$Argument) {
    $p = Start-Process -FilePath $Exe -ArgumentList $Argument -WindowStyle Hidden -PassThru
    if (-not $p.WaitForExit(30000)) { Show-Line "  warning: '$Argument' did not return in 30 s" }
}

# Processes of one AVD only. Command lines are used for matching and are never printed.
function Get-AvdProcess([string]$Name) {
    $pattern = '(-avd\s+"?' + [regex]::Escape($Name) + '"?(\s|$))|(\s@' + [regex]::Escape($Name) + '(\s|$))'
    @(Get-CimInstance Win32_Process | Where-Object { $_.Name -match '^(emulator|qemu-system-.*)\.exe$' -and [string]$_.CommandLine -match $pattern })
}

function Get-HarmonyProcess([string]$Name) {
    $root = "$DevEco\tools\emulator\"
    $pattern = '-hvd\s+"?' + [regex]::Escape($Name) + '"?(\s|$)'
    @(Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -and [string]$_.CommandLine -match $pattern })
}

function Stop-Tree($Processes) {
    foreach ($p in $Processes) {
        if (Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue) {
            Get-ToolText "$env:SystemRoot\System32\taskkill.exe" @('/PID', "$($p.ProcessId)", '/T', '/F') | Out-Null
        }
    }
}

$owner = "free-ram restart-emulator-windows"
$tookLock = $false
function Lock-Take {
    if ($NoLock) { return }
    $file = Join-Path $LockPath 'owner'
    if (Test-Path -LiteralPath $LockPath) {
        $held = "$(Get-Content -LiteralPath $file -Raw -ErrorAction SilentlyContinue)" # empty when there is no owner file
        if (-not $Force) { Show-Line "The shared lock is held by: $($held.Trim())"; Show-Line 'Pass -Force only when nobody is debugging on this emulator.'; if ($Yes) { exit 3 } else { return } }
        Show-Line "Overriding the shared lock held by: $($held.Trim())"
    }
    if ($Yes) {
        $parent = Split-Path $LockPath
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force $parent | Out-Null }
        # Without -Force this fails if the folder exists, so a session that took the lock a moment ago keeps it.
        try { New-Item -ItemType Directory $LockPath -Force:$Force -ErrorAction Stop | Out-Null }
        catch { Show-Line "Could not take the shared lock: $($_.Exception.Message)"; exit 3 }
        Set-Content -LiteralPath $file -Value "$owner, $(Get-Date -Format s)"
        $script:tookLock = $true
    }
}
function Lock-Release {
    if (-not $script:tookLock) { return }
    $file = Join-Path $LockPath 'owner'
    $held = [string](Get-Content -LiteralPath $file -Raw -ErrorAction SilentlyContinue)
    if ($held -like "$owner*") {
        Remove-Item -LiteralPath $file
        [IO.Directory]::Delete($LockPath) # not recursive: fails if anything else is inside
        Show-Line 'Shared lock released.'
    }
}

# Stops the running processes of the AVD: first politely through adb, then the whole process tree.
function Stop-OldAndroid($Old, [string]$Adb, [string]$Serial) {
    if ($Old.Count -eq 0) { return }
    $serialOld = $Serial
    foreach ($p in $Old) { if ([string]$p.CommandLine -match '-port\s+(\d+)') { $serialOld = "emulator-$($Matches[1])" } }
    Invoke-Step "ask $serialOld to quit (adb emu kill)" { Get-ToolText $Adb @('-s', $serialOld, 'emu', 'kill') 10; Start-Sleep -Seconds 5 }
    Invoke-Step "force-stop the process tree of AVD $Avd (works when it is hung or busy)" {
        Stop-Tree (Get-AvdProcess $Avd)
        Start-Sleep -Seconds 3
        if (@(Get-AvdProcess $Avd).Count -gt 0) { throw "processes of $Avd are still alive" }
    }
}

# Waits for sys.boot_completed, then checks that no old process survived. Returns the new processes.
function Wait-AndroidBoot([string]$Adb, [string]$Serial, $Old, [string]$LogName) {
    Start-Sleep -Seconds 20
    if (@(Get-AvdProcess $Avd).Count -eq 0) { throw "no process of AVD $Avd after 20 s; see %TEMP%\$LogName" }
    $deadline = (Get-Date).AddSeconds($BootTimeoutSeconds)
    do {
        Start-Sleep -Seconds 5
        $booted = (Get-ToolText $Adb @('-s', $Serial, 'shell', 'getprop', 'sys.boot_completed') 15).Trim()
    } until ($booted -eq '1' -or (Get-Date) -gt $deadline)
    $new = @(Get-AvdProcess $Avd)
    if ($booted -ne '1') { throw "$Serial did not finish booting in $BootTimeoutSeconds s; see %TEMP%\$LogName" }
    $reused = @($new | Where-Object { $Old.ProcessId -contains $_.ProcessId })
    if ($reused.Count -gt 0) { throw "an old process survived: $($reused.ProcessId -join ', ')" }
    return $new
}

function Restart-Android {
    $emulator = Join-Path $Sdk 'emulator\emulator.exe'
    $adb = Join-Path $Sdk 'platform-tools\adb.exe'
    if (-not (Test-Path -LiteralPath $emulator)) { throw "emulator.exe not found under the SDK; pass -Sdk" }
    if ((& $emulator -list-avds) -notcontains $Avd) { throw "AVD '$Avd' does not exist. List them with: emulator -list-avds" }
    $avdHome = if ($env:ANDROID_AVD_HOME) { $env:ANDROID_AVD_HOME } else { "$env:USERPROFILE\.android\avd" }
    $avdDir = Join-Path $avdHome "$Avd.avd"
    $serial = "emulator-$Port"

    $old = @(Get-AvdProcess $Avd)
    Show-Line "AVD $Avd : $($old.Count) running process(es) $(($old.ProcessId) -join ', ')"
    Stop-OldAndroid $old $adb $serial
    Invoke-Step 'restart the adb server (drops sessions that still hold the old emulator)' {
        Get-ToolText $adb @('kill-server') 20
        Start-Server $adb 'start-server'
    }
    if ($Yes -and @(Get-AvdProcess $Avd).Count -gt 0) { throw "Cannot continue: AVD $Avd is still running (try an elevated PowerShell)." }

    $locks = @(Get-ChildItem -LiteralPath $avdDir -Filter '*.lock' -Force -ErrorAction SilentlyContinue)
    foreach ($lock in $locks) {
        Invoke-Step "delete the stale AVD lock $($lock.Name)" { Remove-Item -LiteralPath $lock.FullName -Recurse -Force }
    }

    $arguments = @('-avd', $Avd, '-port', "$Port", '-no-snapshot')
    if ($ReadOnly) { $arguments += '-read-only' }
    if ($Headless) { $arguments += @('-no-window', '-no-audio', '-gpu', 'swiftshader_indirect') }
    # One log per start: an old emulator that is still shutting down keeps its log open, and a start
    # that redirects to the same file then fails without starting anything.
    $logName = "emulator-$Avd-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
    $log = Join-Path $env:TEMP $logName
    Invoke-Step "start: emulator $($arguments -join ' ')  (log: %TEMP%\$logName)" {
        $command = '/d /s /c ""' + $emulator + '" ' + ($arguments -join ' ') + ' > "' + $log + '" 2>&1"'
        Start-Process -FilePath $env:ComSpec -ArgumentList $command -WindowStyle Hidden # the emulator writes its own log
    }
    if (-not $Yes) { return }

    $new = @(Wait-AndroidBoot $adb $serial $old $logName)
    Show-Line "RESULT: $serial booted. old PIDs [$($old.ProcessId -join ', ')] new PIDs [$($new.ProcessId -join ', ')]"
}

# Waits until an emulator target reports bootevent.boot.completed; returns that target, or '' on timeout.
function Wait-HarmonyBoot([string]$Hdc) {
    $deadline = (Get-Date).AddSeconds($BootTimeoutSeconds)
    do {
        Start-Sleep -Seconds 5
        $target = @((Get-ToolText $Hdc @('list', 'targets') 15) -split "`r?`n" | Where-Object { $_ -match '127\.0\.0\.1:\d+' }) | Select-Object -First 1
        $booted = if ($target) { (Get-ToolText $Hdc @('-t', $target.Trim(), 'shell', 'param', 'get', 'bootevent.boot.completed') 15).Trim() } else { '' }
        if ($booted -eq 'true') { return $target.Trim() }
    } until ((Get-Date) -gt $deadline)
    return ''
}

function Restart-HarmonyOS {
    $emulator = "$DevEco\tools\emulator\Emulator.exe"
    $hdc = "$DevEco\sdk\default\openharmony\toolchains\hdc.exe"
    $deployed = "$env:LOCALAPPDATA\Huawei\Emulator\deployed"
    if (-not (Test-Path -LiteralPath $emulator)) { throw 'HarmonyOS Emulator.exe not found; pass -DevEco' }
    $entry = Get-Content -LiteralPath "$deployed\lists.json" -Raw | ConvertFrom-Json | ForEach-Object { $_ } | Where-Object { $_.name -eq $Harmony }
    if (-not $entry) { throw "HarmonyOS instance '$Harmony' is not in lists.json. List them with: Emulator.exe -list" }
    $imageRoot = @("$env:LOCALAPPDATA\Huawei\Sdk", $entry.'harmonyos.sdk.path') | Where-Object { $_ -and (Test-Path (Join-Path $_ $entry.imageDir)) } | Select-Object -First 1
    if (-not $imageRoot) { throw 'No folder holds the system image of this instance.' }

    $old = @(Get-HarmonyProcess $Harmony)
    Show-Line "HarmonyOS '$Harmony' : $($old.Count) running process(es) $(($old.ProcessId) -join ', ')"
    if ($old.Count -gt 0) {
        Invoke-Step "ask '$Harmony' to quit (Emulator -stop)" { Get-ToolText $emulator @('-stop', "`"$Harmony`"") 20; Start-Sleep -Seconds 5 }
        Invoke-Step "force-stop the process tree of '$Harmony'" {
            Stop-Tree (Get-HarmonyProcess $Harmony)
            Start-Sleep -Seconds 3
            if (@(Get-HarmonyProcess $Harmony).Count -gt 0) { throw "processes of $Harmony are still alive" }
        }
    }
    Invoke-Step 'restart the hdc server' { Get-ToolText $hdc @('kill') 15; Start-Server $hdc 'start' }
    if ($Yes -and @(Get-HarmonyProcess $Harmony).Count -gt 0) { throw "Cannot continue: '$Harmony' is still running." }

    # A bare -hvd fails with "Unable to start the emulator": -path and -imageRoot are required.
    $arguments = @('-hvd', "`"$Harmony`"", '-path', "`"$deployed`"", '-imageRoot', "`"$imageRoot`"")
    Invoke-Step "start: Emulator -hvd `"$Harmony`" -path <deployed> -imageRoot <sdk>" {
        Start-Process -FilePath $emulator -ArgumentList $arguments
    }
    if (-not $Yes) { return }

    $target = Wait-HarmonyBoot $hdc
    $new = @(Get-HarmonyProcess $Harmony)
    if (-not $target) { throw "'$Harmony' did not finish booting in $BootTimeoutSeconds s" }
    $reused = @($new | Where-Object { $old.ProcessId -contains $_.ProcessId })
    if ($reused.Count -gt 0) { throw "an old process survived: $($reused.ProcessId -join ', ')" }
    Show-Line "RESULT: HarmonyOS $($target.Trim()) booted. old PIDs [$($old.ProcessId -join ', ')] new PIDs [$($new.ProcessId -join ', ')]"
}

$code = 0
try {
    Lock-Take
    if ($Avd) { Restart-Android } else { Restart-HarmonyOS }
    if (-not $Yes) { Show-Line 'Dry run: nothing was changed. Add -Yes to act.' }
}
catch { Show-Line "FAILED: $($_.Exception.Message)"; $code = 1 }
finally { Lock-Release }
exit $code
