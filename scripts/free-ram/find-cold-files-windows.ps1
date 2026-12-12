# Find what on C: is worth moving to D:: folders and big files not used for two weeks or more, and
# duplicate big files. Read-only: it never moves, changes or deletes anything. It prints a report and the
# commands that move the cold folders (move-to-d-windows.ps1 -Folder ...).
#
# Usage: find-cold-files-windows.ps1 [-Root <path>...] [-Days 14] [-MinFolderGB 1] [-MinFileMB 200]
#          [-DupMinMB 50] [-Top 30] [-Skip <path fragment>...] [-Out <report.txt>]
#
# "Used" means the newest of last write time and last access time over everything below the folder or
# file. Last access updates are on for this PC (fsutil behavior query disablelastaccess); the script says
# so when they are off, because then the age of a read-only folder can look older than it is.
# Junctions, symlinks and OneDrive placeholders are not followed. Default roots: the user profile,
# C:\w and C:\cylbuild. Folders of Windows, installed programs, sign-in keys, Claude's own state and
# temp files are never listed (-Skip adds more). See docs/Free-RAM.md. This file stays plain ASCII.
[CmdletBinding()]
param(
    [string[]]$Root = @($env:USERPROFILE, 'C:\w', 'C:\cylbuild'),
    [ValidateRange(1, 3650)][int]$Days = 14,
    [double]$MinFolderGB = 1,
    [int]$MinFileMB = 200,
    [int]$DupMinMB = 50,
    [int]$Top = 30,
    [string[]]$Skip = @(),
    [string]$Out
)
$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;

public class ColdNode
{
    public string Path;
    public long Bytes;
    public long Files;
    public long Newest;
    public List<ColdNode> Kids = new List<ColdNode>();
}

public class ColdFile
{
    public string Path;
    public long Bytes;
    public long Newest;
}

public static class ColdScan
{
    public static List<ColdFile> Big = new List<ColdFile>();
    public static long MinBig;
    public static long MinKid;
    public static string[] Skip = new string[0];
    public static int Errors;

    static bool Skipped(string path)
    {
        foreach (string s in Skip)
        {
            if (path.IndexOf(s, StringComparison.OrdinalIgnoreCase) >= 0) return true;
        }
        return false;
    }

    public static ColdNode Scan(string dir)
    {
        ColdNode n = new ColdNode();
        n.Path = dir;
        try
        {
            foreach (FileSystemInfo e in new DirectoryInfo(dir).EnumerateFileSystemInfos())
            {
                try
                {
                    if ((e.Attributes & FileAttributes.ReparsePoint) != 0) continue;
                    DirectoryInfo d = e as DirectoryInfo;
                    if (d != null)
                    {
                        if (Skipped(d.FullName)) continue;
                        ColdNode k = Scan(d.FullName);
                        n.Bytes += k.Bytes;
                        n.Files += k.Files;
                        if (k.Newest > n.Newest) n.Newest = k.Newest;
                        if (k.Bytes >= MinKid) n.Kids.Add(k);
                    }
                    else
                    {
                        FileInfo f = (FileInfo)e;
                        long t = Math.Max(f.LastWriteTimeUtc.Ticks, f.LastAccessTimeUtc.Ticks);
                        n.Bytes += f.Length;
                        n.Files++;
                        if (t > n.Newest) n.Newest = t;
                        if (f.Length >= MinBig)
                        {
                            ColdFile c = new ColdFile();
                            c.Path = f.FullName;
                            c.Bytes = f.Length;
                            c.Newest = t;
                            Big.Add(c);
                        }
                    }
                }
                catch (Exception) { Errors++; }
            }
        }
        catch (Exception) { Errors++; }
        return n;
    }
}
'@

$never = @(
    '\Windows\', '\Program Files', '\ProgramData\Microsoft', '$Recycle.Bin', 'System Volume Information',
    '\AppData\Local\Microsoft', '\AppData\Roaming\Microsoft', '\AppData\Local\Packages', '\AppData\Local\Temp',
    '\.ssh', '\.gnupg', '\.claude', '\.claude-mem', '\.git\', '\w\heavy.lock'
)
[ColdScan]::Skip = [string[]]($never + $Skip)
$bigMB = [Math]::Min($MinFileMB, $DupMinMB)
[ColdScan]::MinBig = [long]$bigMB * 1MB
$minBytes = [long]($MinFolderGB * 1GB)
[ColdScan]::MinKid = [long]([Math]::Max(1, $MinFolderGB / 4) * 1GB)

$now = [DateTime]::UtcNow
$cutoff = $now.AddDays(-$Days).Ticks
$lines = New-Object System.Collections.Generic.List[string]
function Add-Line([string]$Text = '') { $lines.Add($Text); Write-Host $Text }
function Get-Age([long]$Ticks) { if ($Ticks -le 0) { return 9999 } [int][Math]::Floor(($now - [DateTime]::new($Ticks, 'Utc')).TotalDays) }
function Format-GB([long]$Bytes) { '{0,7:N2} GB' -f ($Bytes / 1GB) }

$la = (& fsutil.exe behavior query disablelastaccess 2>$null) -join ' '
Add-Line "Cold-file report, $(Get-Date -Format 'yyyy-MM-dd HH:mm'): not used for $Days days or more (newest of write and access time)."
if ($la -match 'DisableLastAccess\s*=\s*[13]') { Add-Line 'Warning: last access updates are OFF on this PC; the age of a folder that is only read can look too old. Check before you move.' }
Add-Line "C: free $([Math]::Round((Get-PSDrive C).Free / 1GB, 1)) GB. Roots: $($Root -join ', ')"

$roots = @()
foreach ($r in $Root) {
    if (-not (Test-Path -LiteralPath $r)) { Add-Line "  root missing, skipped: $r"; continue }
    $t = [ColdScan]::Scan((Get-Item -LiteralPath $r -Force).FullName)
    $roots += $t
    Add-Line ("  scanned {0}: {1} files, {2}" -f $t.Path, $t.Files, (Format-GB $t.Bytes).Trim())
}
if ([ColdScan]::Errors) { Add-Line "  $([ColdScan]::Errors) entries could not be read (access denied or in use); they are not counted." }

# --- Cold folders: the highest folder whose whole content is cold. Its children are not listed again.
$picked = New-Object System.Collections.Generic.List[object]
function Select-Cold($Node) {
    foreach ($k in $Node.Kids) {
        if ($k.Bytes -ge $minBytes -and $k.Newest -lt $cutoff) { $picked.Add($k) } else { Select-Cold $k }
    }
}
foreach ($t in $roots) { Select-Cold $t }
$sorted = @($picked | Sort-Object Bytes -Descending)
Add-Line ''
Add-Line "## Cold folders of $MinFolderGB GB or more ($($sorted.Count) found)"
foreach ($f in ($sorted | Select-Object -First $Top)) { Add-Line ('{0}  {1,4} days  {2}' -f (Format-GB $f.Bytes), (Get-Age $f.Newest), $f.Path) }
Add-Line ("Total of the folders listed: {0}" -f (Format-GB ([long](($sorted | Select-Object -First $Top | Measure-Object Bytes -Sum).Sum))).Trim())

# --- Cold big files that are not inside a cold folder above.
$coldDirs = @($sorted | ForEach-Object { $_.Path.TrimEnd('\') + '\' })
$files = @([ColdScan]::Big)
$bigCold = @($files | Where-Object {
        $p = $_.Path
        $_.Bytes -ge [long]$MinFileMB * 1MB -and $_.Newest -lt $cutoff -and -not ($coldDirs | Where-Object { $p.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) })
    } | Sort-Object Bytes -Descending)
Add-Line ''
Add-Line "## Cold files of $MinFileMB MB or more, outside the folders above ($($bigCold.Count) found)"
foreach ($f in ($bigCold | Select-Object -First $Top)) { Add-Line ('{0}  {1,4} days  {2}' -f (Format-GB $f.Bytes), (Get-Age $f.Newest), $f.Path) }

# --- Duplicates among the big files: same size, same first and last MB, then the same full SHA-256.
function Get-Sha([string]$Path, [long]$Length, [bool]$Full) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $fs = [IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
        try {
            if ($Full -or $Length -le 2MB) { return [BitConverter]::ToString($sha.ComputeHash($fs)) }
            $buf = New-Object byte[] 1MB
            $n = $fs.Read($buf, 0, $buf.Length)
            $head = $sha.ComputeHash($buf, 0, $n)
            $null = $fs.Seek(-1MB, 'End')
            $n = $fs.Read($buf, 0, $buf.Length)
            return [BitConverter]::ToString($head) + [BitConverter]::ToString($sha.ComputeHash($buf, 0, $n))
        } finally { $fs.Dispose() }
    } finally { $sha.Dispose() }
}
$dupSets = @()
$dupFiles = @($files | Where-Object { $_.Bytes -ge [long]$DupMinMB * 1MB })
foreach ($g in ($dupFiles | Group-Object Bytes | Where-Object Count -gt 1)) {
    $byQuick = @{}
    foreach ($f in $g.Group) {
        try { $key = Get-Sha $f.Path $f.Bytes $false } catch { continue }
        if (-not $byQuick.ContainsKey($key)) { $byQuick[$key] = New-Object System.Collections.Generic.List[object] }
        $byQuick[$key].Add($f)
    }
    foreach ($q in $byQuick.Values) {
        if ($q.Count -lt 2) { continue }
        $byFull = @{}
        foreach ($f in $q) {
            try { $key = Get-Sha $f.Path $f.Bytes $true } catch { continue }
            if (-not $byFull.ContainsKey($key)) { $byFull[$key] = New-Object System.Collections.Generic.List[object] }
            $byFull[$key].Add($f)
        }
        foreach ($s in $byFull.Values) { if ($s.Count -ge 2) { $dupSets += , $s } }
    }
}
$dupSets = @($dupSets | Sort-Object { $_[0].Bytes * ($_.Count - 1) } -Descending)
$wasted = 0L
foreach ($s in $dupSets) { $wasted += $s[0].Bytes * ($s.Count - 1) }
Add-Line ''
Add-Line "## Duplicate files of $DupMinMB MB or more ($($dupSets.Count) sets, $((Format-GB $wasted).Trim()) used by the extra copies)"
foreach ($s in ($dupSets | Select-Object -First $Top)) {
    Add-Line ('{0} x {1}' -f (Format-GB $s[0].Bytes).Trim(), $s.Count)
    foreach ($f in ($s | Sort-Object Newest -Descending)) { Add-Line ('    {0,4} days  {1}' -f (Get-Age $f.Newest), $f.Path) }
}
Add-Line 'Nothing is deleted. Keep the copy that a program still opens, and move or delete the others yourself.'

# --- What to run next.
if ($sorted.Count) {
    Add-Line ''
    Add-Line '## Move the cold folders to D: (preview first, then add -Yes; close the programs that use them)'
    $paths = ($sorted | Select-Object -First $Top | ForEach-Object { "'$($_.Path)'" }) -join ','
    Add-Line "powershell -ExecutionPolicy Bypass -File .\scripts\free-ram\move-to-d-windows.ps1 -Folder $paths"
}
if ($Out) {
    [IO.File]::WriteAllLines($Out, $lines.ToArray())
    Write-Host "Report written to $Out"
}
