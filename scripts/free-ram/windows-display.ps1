# Dim every display to nearly black, or restore the saved brightness. Dry run by default; pass -Yes to act.
#
# Usage: windows-display.ps1 [-Yes] [-Percent 0]      dim (saves the old values first)
#        windows-display.ps1 -Restore [-Yes]          put the saved values back
#
# External monitors are set over DDC/CI, laptop panels over WMI. This file stays plain ASCII.
[CmdletBinding()]
param(
    [ValidateRange(0, 100)][int]$Percent = 0,
    [switch]$Restore,
    [switch]$Yes
)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class CylDisplay {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct PhysicalMonitor {
        public IntPtr Handle;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Description;
    }
    delegate bool MonitorEnumProc(IntPtr monitor, IntPtr dc, IntPtr rect, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr clip, MonitorEnumProc proc, IntPtr data);
    [DllImport("dxva2.dll")] static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(IntPtr monitor, out uint count);
    [DllImport("dxva2.dll")] static extern bool GetPhysicalMonitorsFromHMONITOR(IntPtr monitor, uint count, [Out] PhysicalMonitor[] monitors);
    [DllImport("dxva2.dll")] public static extern bool GetMonitorBrightness(IntPtr handle, out uint min, out uint current, out uint max);
    [DllImport("dxva2.dll")] public static extern bool SetMonitorBrightness(IntPtr handle, uint value);
    [DllImport("dxva2.dll")] public static extern bool DestroyPhysicalMonitor(IntPtr handle);
    public static List<PhysicalMonitor> All() {
        var result = new List<PhysicalMonitor>();
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (monitor, dc, rect, data) => {
            uint count;
            if (GetNumberOfPhysicalMonitorsFromHMONITOR(monitor, out count) && count > 0) {
                var items = new PhysicalMonitor[count];
                if (GetPhysicalMonitorsFromHMONITOR(monitor, count, items)) result.AddRange(items);
            }
            return true;
        }, IntPtr.Zero);
        return result;
    }
}
'@

$stateFile = Join-Path $env:LOCALAPPDATA 'free-ram\brightness.json'
$saved = @{}
if (Test-Path -LiteralPath $stateFile) {
    (Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $saved[$_.Name] = [int]$_.Value }
}

$targets = @()
$index = 0
foreach ($monitor in [CylDisplay]::All()) {
    $key = "ddc$index"; $index++
    $min = 0; $current = 0; $max = 0
    if (-not [CylDisplay]::GetMonitorBrightness($monitor.Handle, [ref]$min, [ref]$current, [ref]$max)) {
        Write-Host "$key ($($monitor.Description)): no DDC/CI brightness. Turn it down with the monitor's own buttons, or enable DDC/CI in its menu."
        continue
    }
    $targets += @{ Key = $key; Kind = 'ddc'; Handle = $monitor.Handle; Name = $monitor.Description; Min = [int]$min; Current = [int]$current; Max = [int]$max }
}
foreach ($panel in @(Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightness -ErrorAction SilentlyContinue)) {
    $targets += @{ Key = "wmi:$($panel.InstanceName)"; Kind = 'wmi'; Instance = $panel.InstanceName; Name = 'built-in panel'; Min = 0; Current = [int]$panel.CurrentBrightness; Max = 100 }
}
if ($targets.Count -eq 0) { Write-Host 'No display accepts a software brightness change; lower it by hand.'; exit 1 }

# Save the values before dimming. A value saved earlier is kept, so a second run cannot save "dark".
if (-not $Restore -and $Yes) {
    foreach ($t in $targets) { if (-not $saved.ContainsKey($t.Key)) { $saved[$t.Key] = $t.Current } }
    New-Item -ItemType Directory -Force (Split-Path $stateFile) | Out-Null
    $saved | ConvertTo-Json | Set-Content -LiteralPath $stateFile
}

$failed = 0
foreach ($t in $targets) {
    if ($Restore) {
        if (-not $saved.ContainsKey($t.Key)) { Write-Host "$($t.Key): nothing saved"; continue }
        $value = $saved[$t.Key]
    }
    else { $value = [int][Math]::Round($t.Min + ($t.Max - $t.Min) * $Percent / 100.0) }
    if (-not $Yes) { Write-Host "[dry-run] $($t.Key) ($($t.Name)): $($t.Current) -> $value"; continue }
    if ($t.Kind -eq 'ddc') {
        $ok = [CylDisplay]::SetMonitorBrightness($t.Handle, [uint32]$value)
        Start-Sleep -Milliseconds 800
        $min = 0; $now = 0; $max = 0
        [void][CylDisplay]::GetMonitorBrightness($t.Handle, [ref]$min, [ref]$now, [ref]$max)
    }
    else {
        $method = Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightnessMethods | Where-Object InstanceName -eq $t.Instance
        $ok = $true
        Invoke-CimMethod -InputObject $method -MethodName WmiSetBrightness -Arguments @{ Timeout = 1; Brightness = [byte]$value } | Out-Null
        Start-Sleep -Milliseconds 800
        $now = (Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightness | Where-Object InstanceName -eq $t.Instance).CurrentBrightness
    }
    Write-Host "+ $($t.Key) ($($t.Name)): $($t.Current) -> $now (asked $value)"
    if (-not $ok -or [Math]::Abs([int]$now - $value) -gt 2) { $failed++ }
}
if ($Restore -and $Yes -and $failed -eq 0 -and (Test-Path -LiteralPath $stateFile)) { Remove-Item -LiteralPath $stateFile }
if (-not $Yes) { Write-Host 'Dry run: nothing was changed. Add -Yes to act.' }
if ($failed) { Write-Host "$failed display(s) did not take the value."; exit 1 }
exit 0
