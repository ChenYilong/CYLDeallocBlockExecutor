# Free disk space on C: by moving big folders to another drive and leaving a junction at the old path,
# so every program still finds them where it looked before. Dry run by default; pass -Yes to act.
#
# Usage: move-to-d-windows.ps1 [-Yes] [-Dest D:\CMoved] [-OneDrive [-OneDriveDest D:\OneDrive-moved] [-OneDriveKeep <rel path>]...]
#
# Moved by default: the Ollama model folder (OLLAMA_MODELS or C:\ollama-models), LM Studio (~\.lmstudio),
# Downloads, and Chrome's cache folders (never the profile itself).
# -OneDrive also moves every folder of the OneDrive for Business folder except the ones -OneDriveKeep names
# (default Documents\GitHub). OneDrive does not follow junctions: the next time it runs it removes those
# folders from the cloud (they go to its recycle bin). The local files stay safe on the other drive.
# Folders that still hold cloud-only files are skipped: open OneDrive and download them first.
#
# Each folder is moved with robocopy, checked (same file count and bytes), and only then replaced by a junction.
# A folder whose program is running is skipped. See docs/Free-RAM.md. This file stays plain ASCII.
[CmdletBinding()]
param(
    [switch]$Yes,
    [string]$Dest = 'D:\CMoved',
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

# Move one folder and leave a junction; $Apps are process names that must not be running.
function Move-Folder([string]$Src, [string]$Dst, [string[]]$Apps = @()) {
    if (-not (Test-Path -LiteralPath $Src)) { Write-Host "  missing: $Src"; return }
    $item = Get-Item -LiteralPath $Src -Force
    # OneDrive folders are reparse points too (the cloud filter): only a real junction or symlink counts as moved.
    if (Test-Link $item) { Write-Host "  already moved: $Src -> $($item.Target)"; return }
    $running = if ($Apps.Count) { @(Get-Process -Name $Apps -ErrorAction SilentlyContinue) } else { @() }
    if ($running.Count) { Write-Host "  skip (running: $(($running.ProcessName | Sort-Object -Unique) -join ', ')): $Src"; return }
    $files = @(Get-ChildItem -LiteralPath $Src -Recurse -Force -File -ErrorAction SilentlyContinue)
    # 0x1000 Offline, 0x400000 RecallOnDataAccess: a cloud-only placeholder; copying it would need OneDrive.
    $cloud = @($files | Where-Object { [int]$_.Attributes -band 0x401000 })
    if ($cloud.Count) { Write-Host "  skip ($($cloud.Count) cloud-only files; download them in OneDrive first): $Src"; return }
    if (@(Get-ChildItem -LiteralPath $Src -Recurse -Force -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Link $_ }).Count) {
        Write-Host "  skip (contains a junction or symlink): $Src"; return
    }
    if ((Test-Path -LiteralPath $Dst) -and @(Get-ChildItem -LiteralPath $Dst -Recurse -Force -File -ErrorAction SilentlyContinue).Count) {
        Write-Host "  skip (target is not empty): $Dst"; return
    }
    $gb = [Math]::Round((($files | Measure-Object Length -Sum).Sum) / 1GB, 2)
    if ($gb -gt (Get-FreeDiskGB $Dst) - 5) { Write-Host "  skip (not enough space on $($Dst.Substring(0, 2)) for $gb GB): $Src"; return }
    if (-not $Yes) { Write-Host "[dry-run] move $Src ($gb GB) -> $Dst and leave a junction"; return }

    Write-Host "+ move $Src ($gb GB) -> $Dst"
    $before = Get-Stat $Src
    $readOnly = [bool]($item.Attributes -band [IO.FileAttributes]::ReadOnly)
    & robocopy.exe $Src $Dst /E /MOVE /COPY:DAT /DCOPY:DAT /R:1 /W:1 /NFL /NDL /NP /NJH /NJS | Out-Null
    if ($LASTEXITCODE -ge 8) { Write-Host "  robocopy failed (exit $LASTEXITCODE); check $Src and $Dst by hand"; return }
    $after = Get-Stat $Dst
    if ($before -ne $after) { Write-Host "  MISMATCH: before [$before], on target [$after]; no junction made, check by hand"; return }
    if (Test-Path -LiteralPath $Src) {
        if (@(Get-ChildItem -LiteralPath $Src -Recurse -Force -File -ErrorAction SilentlyContinue).Count) { Write-Host "  files left in $Src; no junction made"; return }
        Remove-Item -LiteralPath $Src -Recurse -Force
    }
    New-Item -ItemType Junction -Path $Src -Target $Dst | Out-Null
    if ($readOnly) { & attrib.exe +r $Src /L | Out-Null } # shell folders such as Downloads keep their look
    Write-Host "  done [$after]"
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
