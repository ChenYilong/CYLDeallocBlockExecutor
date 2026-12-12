# Free disk space on C: by moving big folders to another drive and leaving a junction at the old path,
# so every program still finds them where it looked before. Dry run by default; pass -Yes to act.
#
# Usage: move-to-d-windows.ps1 [-Yes] [-Dest D:\CMoved] [-Folder <path>...] [-OneDrive [-OneDriveDest D:\OneDrive-moved] [-OneDriveKeep <rel path>]...]
#
# Moved by default: the Ollama model folder (OLLAMA_MODELS or C:\ollama-models), LM Studio (~\.lmstudio),
# Downloads, Chrome's cache folders (never the profile itself), the Android user folder (~\.android: AVDs,
# keys) and claude-mem's database backups (~\.claude-mem\backups). -Gradle adds the Gradle home (~\.gradle),
# which is off by default: it has about 380,000 small files, and on this PC's USB drive the copy ran at about
# 4 files a second (hours) and builds would then run from that drive. -Folder adds any folders you name, for example the cold folders
# that find-cold-files-windows.ps1 lists; they go to <Dest>\Cold\<path with \ replaced by __>.
# The Android folder waits until no emulator or adb runs; the Gradle home until no Gradle or Kotlin daemon
# runs (gradle --stop). Emulator boots from a USB drive are slower than from the internal disk.
# -OneDrive also moves every folder of the OneDrive for Business folder except the ones -OneDriveKeep names
# (default Documents\GitHub). OneDrive does not follow junctions: the next time it runs it removes those
# folders from the cloud (they go to its recycle bin). The local files stay safe on the other drive.
# Folders that still hold cloud-only files are skipped: open OneDrive and download them first.
#
# Each folder is copied with robocopy, checked (same file count and bytes), and only then deleted and
# replaced by a junction, so a failure leaves the original in place. The junction lives on C: (NTFS) and
# points to the other drive, which may be exFAT. -Sync is for a target that was pre-copied with robocopy
# while the programs ran (a big folder): the same copy is then finished with /MIR, which makes the target an
# exact mirror (it deletes extra files there), so use it only for such a target. The copy runs with 8 threads.
# A folder whose program is running is skipped. See docs/Free-RAM.md. This file stays plain ASCII.
[CmdletBinding()]
param(
    [switch]$Yes,
    [string]$Dest = 'D:\CMoved',
    [string[]]$Folder = @(),
    [switch]$Sync,
    [switch]$Gradle,
    [switch]$OneDrive,
    [string]$OneDriveDest = 'D:\OneDrive-moved',
    [string[]]$OneDriveKeep = @('Documents\GitHub')
)
$ErrorActionPreference = 'Stop'

function Get-FreeDiskGB([string]$Path) { [Math]::Round((Get-PSDrive ($Path.Substring(0, 1))).Free / 1GB, 1) }
function Get-Stat([string]$Path) {
    $m = Get-ChildItem -LiteralPath $Path -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum
    "$($m.Count) files $([long]$m.Sum) bytes"
}
function Test-Link($Item) { $Item.LinkType -in @('Junction', 'SymbolicLink') }

function Get-FileList([string]$Path) { @(Get-ChildItem -LiteralPath $Path -Recurse -Force -File -ErrorAction SilentlyContinue) }

# Why $Src cannot move now, or $null when it can. $Apps are process names that must not be running.
function Get-MoveBlocker([string]$Src, [string]$Dst, [string[]]$Apps, [object[]]$Files, [string]$CmdMatch) {
    $running = if ($Apps.Count) { @(Get-Process -Name $Apps -ErrorAction SilentlyContinue) } else { @() }
    if ($running.Count) { return "running: $(($running.ProcessName | Sort-Object -Unique) -join ', ')" }
    if ($CmdMatch) {
        $users = @(Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -match $CmdMatch })
        if ($users.Count) { return "in use by $($users.Count) process(es): $(($users.Name | Sort-Object -Unique) -join ', ')" }
    }
    # 0x1000 Offline, 0x400000 RecallOnDataAccess: a cloud-only placeholder; copying it would need OneDrive.
    $cloud = @($Files | Where-Object { [int]$_.Attributes -band 0x401000 })
    if ($cloud.Count) { return "$($cloud.Count) cloud-only files; download them in OneDrive first" }
    if (@(Get-ChildItem -LiteralPath $Src -Recurse -Force -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Link $_ }).Count) { return 'contains a junction or symlink' }
    if (-not $Sync -and (Test-Path -LiteralPath $Dst) -and (Get-FileList $Dst).Count) { return "target is not empty: $Dst" }
    $gb = [Math]::Round((($Files | Measure-Object Length -Sum).Sum) / 1GB, 2)
    if ($gb -gt (Get-FreeDiskGB $Dst) - 5) { return "not enough space on $($Dst.Substring(0, 2)) for $gb GB" }
    return $null
}

# Move one folder and leave a junction. Messages go to the output stream (shown on the console).
function Move-Folder([string]$Src, [string]$Dst, [string[]]$Apps = @(), [string]$CmdMatch = '') {
    if (-not (Test-Path -LiteralPath $Src)) { Write-Output "  missing: $Src"; return }
    $item = Get-Item -LiteralPath $Src -Force
    # OneDrive folders are reparse points too (the cloud filter): only a real junction or symlink counts as moved.
    if (Test-Link $item) { Write-Output "  already moved: $Src -> $($item.Target)"; return }
    $files = Get-FileList $Src
    $blocker = Get-MoveBlocker $Src $Dst $Apps $files $CmdMatch
    if ($blocker) { Write-Output "  skip ($blocker): $Src"; return }
    $gb = [Math]::Round((($files | Measure-Object Length -Sum).Sum) / 1GB, 2)
    if (-not $Yes) { Write-Output "[dry-run] move $Src ($gb GB) -> $Dst and leave a junction"; return }

    Write-Output "+ move $Src ($gb GB) -> $Dst"
    $before = Get-Stat $Src
    $readOnly = [bool]($item.Attributes -band [IO.FileAttributes]::ReadOnly)
    $mode = if ($Sync) { "/MIR" } else { "/E" }
    & robocopy.exe $Src $Dst $mode /MT:8 /COPY:DAT /DCOPY:DAT /R:1 /W:1 /NFL /NDL /NP /NJH /NJS | Out-Null
    if ($LASTEXITCODE -ge 8) { Write-Output "  robocopy failed (exit $LASTEXITCODE); $Src is untouched, check $Dst by hand"; return }
    $after = Get-Stat $Dst
    if ($before -ne $after) { Write-Output "  MISMATCH: before [$before], on target [$after]; $Src is untouched, no junction made, check by hand"; return }
    Remove-Item -LiteralPath $Src -Recurse -Force
    if (Test-Path -LiteralPath $Src) { Write-Output "  could not delete all of $Src (copy on $Dst is complete); no junction made, check by hand"; return }
    New-Item -ItemType Junction -Path $Src -Target $Dst | Out-Null
    if ($readOnly) { & attrib.exe +r $Src /L | Out-Null } # shell folders such as Downloads keep their look
    Write-Output "  done [$after]"
}

Write-Host "Free disk before: C: $(Get-FreeDiskGB 'C:') GB, $($Dest.Substring(0, 2)) $(Get-FreeDiskGB $Dest) GB"
if (-not (Test-Path -LiteralPath $Dest.Substring(0, 3))) { Write-Host "Drive $($Dest.Substring(0, 2)) not found: nothing moved."; return }
if ($Yes) { New-Item -ItemType Directory -Force $Dest | Out-Null }

# --- LLM models.
$ollama = if ($env:OLLAMA_MODELS) { $env:OLLAMA_MODELS } else { [Environment]::GetEnvironmentVariable('OLLAMA_MODELS', 'User') }
if (-not $ollama) { $ollama = 'C:\ollama-models' }
if ($ollama.StartsWith('C:', [StringComparison]::OrdinalIgnoreCase)) { Move-Folder $ollama "$Dest\ollama-models" @('ollama', 'ollama app') }
Move-Folder "$env:USERPROFILE\.lmstudio" "$Dest\lmstudio" @('LM Studio', 'lms')

# --- Downloads (the shell folder keeps its path; new downloads land on the other drive).
Move-Folder "$env:USERPROFILE\Downloads" "$Dest\Downloads"

# --- Chrome caches only: never the profile (sign-ins, history).
$ud = "$env:LOCALAPPDATA\Google\Chrome\User Data"
$chromeCaches = [ordered]@{
    'Default\Cache' = 'Default-Cache'; 'Default\Code Cache' = 'Default-CodeCache'; 'Default\GPUCache' = 'Default-GPUCache'
    'Default\Shared Dictionary' = 'Default-SharedDictionary'; 'component_crx_cache' = 'component_crx_cache'
    'optimization_guide_model_store' = 'optimization_guide_model_store'; 'GrShaderCache' = 'GrShaderCache'; 'ShaderCache' = 'ShaderCache'
}
foreach ($k in $chromeCaches.Keys) { Move-Folder "$ud\$k" "$Dest\chrome\$($chromeCaches[$k])" @('chrome') }

# --- Android user folder (AVDs, adb keys) and Gradle home. Both keep their path through the junction.
Move-Folder "$env:USERPROFILE\.android" "$Dest\android" @('qemu-system-x86_64', 'qemu-system-aarch64', 'adb', 'studio64')
Move-Folder "$env:USERPROFILE\.claude-mem\backups" "$Dest\claude-mem-backups" @()
$gradleHome = if ($env:GRADLE_USER_HOME) { $env:GRADLE_USER_HOME } else { "$env:USERPROFILE\.gradle" }
if ($Gradle -and $gradleHome.StartsWith('C:', [StringComparison]::OrdinalIgnoreCase)) {
    Move-Folder $gradleHome "$Dest\gradle" @('studio64') ([Regex]::Escape($gradleHome) + '|GradleDaemon|org\.gradle|kotlin-compiler|KotlinCompileDaemon')
}

# --- Folders named with -Folder, for example the cold folders that find-cold-files-windows.ps1 lists.
# powershell.exe -File passes -Folder a,b as ONE string: split it at a comma that starts a drive path.
foreach ($f in @($Folder | ForEach-Object { $_ -split ',(?=[A-Za-z]:\\)' })) {
    $full = [IO.Path]::GetFullPath($f).TrimEnd('\')
    if ($full.Length -le 3 -or $full -match '^(?i)C:\\(Windows|Program Files|Program Files \(x86\)|ProgramData|Users)$') { Write-Output "  refused: $full"; continue }
    Move-Folder $full (Join-Path $Dest ('Cold\' + ($full.Substring(3) -replace '[\\/:]+', '__'))) @() ([Regex]::Escape($full))
}

# --- OneDrive for Business, opt-in.
if ($OneDrive) {
    $od = $env:OneDriveCommercial
    if (-not $od -or -not (Test-Path -LiteralPath $od)) { Write-Host '  OneDrive for Business folder not found.' }
    else {
        $keepFull = @($OneDriveKeep | ForEach-Object { (Join-Path $od $_).TrimEnd('\') })
        # A folder is moved whole unless a kept path is inside it; then its children are visited instead.
        $queue = New-Object System.Collections.Queue
        $queue.Enqueue($od)
        while ($queue.Count) {
            $dir = $queue.Dequeue()
            foreach ($c in @(Get-ChildItem -LiteralPath $dir -Force -Directory)) {
                $full = $c.FullName.TrimEnd('\')
                if ($keepFull -contains $full) { Write-Host "  keep: $full"; continue }
                if (@($keepFull | Where-Object { $_.StartsWith("$full\", [StringComparison]::OrdinalIgnoreCase) }).Count) { $queue.Enqueue($full); continue }
                if ($c.Name.StartsWith('.')) { continue }
                Move-Folder $full (Join-Path $OneDriveDest $full.Substring($od.Length + 1)) @('OneDrive', 'WeChat', 'Weixin', 'WeChatAppEx')
            }
        }
    }
}

Write-Host "Free disk now: C: $(Get-FreeDiskGB 'C:') GB, $($Dest.Substring(0, 2)) $(Get-FreeDiskGB $Dest) GB"
if (-not $Yes) { Write-Host 'Dry run: nothing was moved. Add -Yes to act.' }
