# Applies (or undoes) the macOS-style icon theme for the CURRENT USER. No administrator rights, nothing outside your profile:
#   - registry: per-user keys under HKCU only (folders, drives, This PC, Recycle Bin, Network, and the file types Windows itself owns:
#     .txt .zip .bat .cmd .ps1 .ini .reg .dll). Icons of installed apps and of file types owned by an app are not touched.
#   - six personal folders (Desktop, Documents, Downloads, Pictures, Music, Videos): their desktop.ini gets an icon line.
# Everything it changes is first written to backup.json (kept from the very first Apply), and -Restore puts it all back.
#
#   apply-icons.ps1 -Apply            apply the theme
#   apply-icons.ps1 -Restore          undo everything this script ever changed
#   apply-icons.ps1 -Apply -DryRun    list what would change, change nothing
#   apply-icons.ps1 -Check            read back what is really set on this PC (changes nothing)
#   apply-icons.ps1 -RefreshCache     clear Windows' icon cache and restart File Explorer so new icons show up
param([switch]$Apply, [switch]$Restore, [switch]$DryRun, [switch]$Check, [switch]$RefreshCache)
$ErrorActionPreference = 'Stop'
$iconDir = Join-Path $env:LOCALAPPDATA 'DeskWidgets\icon-theme'
[Console]::OutputEncoding = [Text.Encoding]::UTF8      # keeps non-English folder names readable in the dashboard
$icons = Join-Path $PSScriptRoot 'icons'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'native.ps1')
$backupFile = Join-Path $DataDir 'icon-theme-backup.json'          # what to put back on Restore; kept with your other settings
$oldBackup = Join-Path $PSScriptRoot 'backup.json'
if (-not (Test-Path $backupFile) -and (Test-Path $oldBackup)) { Move-Item $oldBackup $backupFile }
$HKCU = [Microsoft.Win32.Registry]::CurrentUser
$HKCR = [Microsoft.Win32.Registry]::ClassesRoot

Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class Shn {
    [DllImport("shell32.dll")] public static extern void SHChangeNotify(int e, uint f, IntPtr a, IntPtr b);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern void SHChangeNotify(int e, uint f, string a, IntPtr b);
}
"@

# ---------------------------------------------------------------- backup file
$script:bk = @{ Reg = @(); Ini = @() }
if (Test-Path $backupFile) {
    try {
        $j = Get-Content $backupFile -Raw | ConvertFrom-Json
        $script:bk.Reg = @($j.Reg | ForEach-Object { @{ Id = $_.Id; Sub = $_.Sub; Name = $_.Name; KeyExisted = [bool]$_.KeyExisted; ParentExisted = [bool]$_.ParentExisted; Had = [bool]$_.Had; Old = $_.Old } })
        $script:bk.Ini = @($j.Ini | ForEach-Object { @{ Dir = $_.Dir; Existed = [bool]$_.Existed; Text = $_.Text; FileAttr = $_.FileAttr; DirAttr = $_.DirAttr } })
    } catch { throw "backup.json is unreadable; fix or delete it before running again ($_)" }
}
function Save-Backup { ($script:bk | ConvertTo-Json -Depth 6) | Set-Content -Path $backupFile -Encoding UTF8 }

$script:said = New-Object Collections.Generic.List[string]
function Say([string]$t) { $script:said.Add($t); Write-Output $t }

# ---------------------------------------------------------------- registry (HKCU only)
function Reg-Set([string]$sub, [string]$name, [string]$val) {
    $id = "$sub|$name"
    if (-not ($script:bk.Reg | Where-Object { $_.Id -eq $id })) {
        $k = $HKCU.OpenSubKey($sub); $had = $false; $old = $null
        if ($k) { if ($k.GetValueNames() -contains $name) { $had = $true; $old = [string]$k.GetValue($name, $null, 'DoNotExpandEnvironmentNames') }; $k.Close() }
        $parent = $sub.Substring(0, $sub.LastIndexOf('\'))
        $pk = $HKCU.OpenSubKey($parent); $pe = [bool]$pk; if ($pk) { $pk.Close() }
        $script:bk.Reg += @{ Id = $id; Sub = $sub; Name = $name; KeyExisted = [bool]($HKCU.OpenSubKey($sub)); ParentExisted = $pe; Had = $had; Old = $old }
    }
    if ($DryRun) { Say ("would set  HKCU\$sub  [" + $(if ($name) { $name } else { '(Default)' }) + "] = $val"); return }
    $k = $HKCU.CreateSubKey($sub); $k.SetValue($name, $val, [Microsoft.Win32.RegistryValueKind]::String); $k.Close()
}
function Reg-Undo($e) {
    $k = $HKCU.OpenSubKey($e.Sub, $true)
    if ($k) {
        if ($e.Had) { $k.SetValue($e.Name, [string]$e.Old, [Microsoft.Win32.RegistryValueKind]::String) } else { $k.DeleteValue($e.Name, $false) }
        $empty = ($k.ValueCount -eq 0 -and $k.SubKeyCount -eq 0); $k.Close()
        if ($empty -and -not $e.KeyExisted) {
            try { $HKCU.DeleteSubKey($e.Sub, $false) } catch { }
            $parent = $e.Sub.Substring(0, $e.Sub.LastIndexOf('\'))
            $pk = $HKCU.OpenSubKey($parent)
            if ($pk) { $pe = ($pk.ValueCount -eq 0 -and $pk.SubKeyCount -eq 0); $pk.Close(); if ($pe -and -not $e.ParentExisted) { try { $HKCU.DeleteSubKey($parent, $false) } catch { } } }
        }
    }
}

# ---------------------------------------------------------------- personal folders (desktop.ini)
function Set-FolderIcon([string]$dir, [string]$ico) {
    if (-not (Test-Path -LiteralPath $dir)) { return }
    $ini = Join-Path $dir 'desktop.ini'
    $existed = Test-Path -LiteralPath $ini
    if (-not ($script:bk.Ini | Where-Object { $_.Dir -eq $dir })) {
        $text = $null; $fa = $null
        if ($existed) { $text = [IO.File]::ReadAllText($ini); $fa = [int](Get-Item -LiteralPath $ini -Force).Attributes }
        $script:bk.Ini += @{ Dir = $dir; Existed = $existed; Text = $text; FileAttr = $fa; DirAttr = [int](Get-Item -LiteralPath $dir -Force).Attributes }
    }
    if ($DryRun) { Say "would set  $dir\desktop.ini  IconResource = $ico,0"; return }
    $lines = @(); if ($existed) { $lines = @(([IO.File]::ReadAllText($ini)) -split "`r?`n") }
    $out = New-Object Collections.Generic.List[string]; $inShell = $false; $done = $false; $sawShell = $false
    foreach ($l in $lines) {
        if ($l -match '^\s*\[(.+)\]\s*$') {
            if ($inShell -and -not $done) { $out.Add("IconResource=$ico,0"); $done = $true }
            $inShell = ($Matches[1] -eq '.ShellClassInfo'); if ($inShell) { $sawShell = $true }
            $out.Add($l); continue
        }
        if ($inShell -and $l -match '^\s*(IconResource|IconFile|IconIndex)\s*=') { if (-not $done -and $l -match '^\s*IconResource') { $out.Add("IconResource=$ico,0"); $done = $true }; continue }
        if ($l -ne '' -or $out.Count -gt 0) { $out.Add($l) }
    }
    if (-not $sawShell) { $out.Insert(0, '[.ShellClassInfo]'); $out.Insert(1, "IconResource=$ico,0") }
    elseif (-not $done) { $idx = $out.FindIndex({ param($x) $x -match '^\s*\[\.ShellClassInfo\]' }); $out.Insert($idx + 1, "IconResource=$ico,0") }
    $text = (($out | Where-Object { $_ -ne $null }) -join "`r`n").TrimEnd() + "`r`n"
    if ($existed) { (Get-Item -LiteralPath $ini -Force).Attributes = 'Normal' }
    [IO.File]::WriteAllText($ini, $text, [Text.Encoding]::Unicode)
    (Get-Item -LiteralPath $ini -Force).Attributes = 'Hidden, System'
    $d = Get-Item -LiteralPath $dir -Force; $d.Attributes = $d.Attributes -bor [IO.FileAttributes]::ReadOnly
}
function Ini-Undo($e) {
    $ini = Join-Path $e.Dir 'desktop.ini'
    if (-not (Test-Path -LiteralPath $e.Dir)) { return }
    if (Test-Path -LiteralPath $ini) { (Get-Item -LiteralPath $ini -Force).Attributes = 'Normal' }
    if ($e.Existed) { [IO.File]::WriteAllText($ini, [string]$e.Text, [Text.Encoding]::Unicode); (Get-Item -LiteralPath $ini -Force).Attributes = [IO.FileAttributes][int]$e.FileAttr }
    else { Remove-Item -LiteralPath $ini -Force -ErrorAction SilentlyContinue }
    (Get-Item -LiteralPath $e.Dir -Force).Attributes = [IO.FileAttributes][int]$e.DirAttr
}

function Refresh-Shell($paths) {
    [Shn]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)              # SHCNE_ASSOCCHANGED
    foreach ($p in $paths) { if ($p) { [Shn]::SHChangeNotify(0x00002000, 0x0005, $p, [IntPtr]::Zero) } }   # SHCNE_UPDATEITEM
    try { Start-Process -FilePath "$env:windir\System32\ie4uinit.exe" -ArgumentList '-show' -WindowStyle Hidden } catch { }
}

# ---------------------------------------------------------------- restore
if ($Restore) {
    if (-not (Test-Path $backupFile)) { Say 'Nothing to restore: no backup found (the theme was never applied).'; return }
    $rev = @($script:bk.Reg); [Array]::Reverse($rev)
    foreach ($e in $rev) { Reg-Undo $e }
    foreach ($e in $script:bk.Ini) { Ini-Undo $e }
    Remove-Item $backupFile -Force
    Remove-Item (Join-Path $env:LOCALAPPDATA 'DeskWidgets\icon-theme') -Recurse -Force -ErrorAction SilentlyContinue
    Refresh-Shell (@($script:bk.Ini | ForEach-Object { $_.Dir }))
    Say ("Restored {0} registry entries and {1} folders. Your original icons are back (sign out and in if some are slow to refresh)." -f $script:bk.Reg.Count, $script:bk.Ini.Count)
    return
}

function Read-Reg($root, [string]$sub, [string]$name) {
    $k = $root.OpenSubKey($sub); if (-not $k) { return $null }
    $v = $k.GetValue($name, $null, 'DoNotExpandEnvironmentNames'); $k.Close(); $v
}
if ($Check) {
    $n = @(Get-ChildItem $iconDir -Filter *.ico -ErrorAction SilentlyContinue).Count
    Say "Icon files: $n found in $iconDir"
    $present = 0; $missing = @()
    foreach ($e in $script:bk.Reg) { if (Read-Reg $HKCU $e.Sub $e.Name) { $present++ } else { $missing += $e.Sub } }
    Say ("Registry entries from the backup: {0} of {1} present" -f $present, $script:bk.Reg.Count + $(if ($missing.Count) { ' (first missing: ' + $missing[0] + ')' } else { '' }))
    Say ("Folder icon as Windows sees it: " + (Read-Reg $HKCR 'Folder\DefaultIcon' ''))
    Say ("Drive C: icon: " + (Read-Reg $HKCU 'Software\Classes\Applications\Explorer.exe\Drives\C\DefaultIcon' ''))
    $dl = Join-Path $env:USERPROFILE 'Downloads\desktop.ini'
    $line = if (Test-Path -LiteralPath $dl) { ([IO.File]::ReadAllText($dl) -split "`r?`n" | Where-Object { $_ -match '^IconResource' } | Select-Object -First 1) } else { $null }
    Say ("Downloads desktop.ini: " + $(if ($line) { $line } else { 'no IconResource line' }))
    Say ("Recycle Bin icon: " + (Read-Reg $HKCU 'Software\Microsoft\Windows\CurrentVersion\Explorer\CLSID\{645FF040-5081-101B-9F08-00AA002F954E}\DefaultIcon' ''))
    return
}
if ($RefreshCache) {
    Say 'Clearing the icon cache and restarting File Explorer (the taskbar flickers for a moment)...'
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 1500
    $ex = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer'
    Remove-Item (Join-Path $env:LOCALAPPDATA 'IconCache.db') -Force -ErrorAction SilentlyContinue
    Get-ChildItem $ex -Filter 'iconcache_*.db' -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 3
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    Refresh-Shell @()
    Say 'Done. Open File Explorer to look at the icons.'
    return
}

if (-not $Apply) { 'Use -Apply, -Restore, -Check, -RefreshCache, or -Apply -DryRun.'; return }

# ---------------------------------------------------------------- apply
foreach ($f in 'folder', 'folder-documents', 'drive', 'bin-empty', 'file-txt') { if (-not (Test-Path (Join-Path $icons "$f.ico"))) { throw "icons are missing - run make-icons.ps1 first" } }
# the icons are copied next to your profile so they keep working even if drive T: is not ready at sign-in
$iconDir = Join-Path $env:LOCALAPPDATA 'DeskWidgets\icon-theme'
function Ico([string]$n) { Join-Path $iconDir "$n.ico" }
if (-not $DryRun) { New-Item -ItemType Directory -Force $iconDir | Out-Null; Copy-Item (Join-Path $icons '*.ico') $iconDir -Force }

# all folders
Reg-Set 'Software\Classes\Folder\DefaultIcon' '' (Ico 'folder')
Reg-Set 'Software\Classes\Directory\DefaultIcon' '' (Ico 'folder')
# drives: one per letter, then a general fallback
$sys = $env:SystemDrive.TrimEnd(':', '\')
foreach ($d in [IO.DriveInfo]::GetDrives()) {
    $letter = $d.Name.Substring(0, 1)
    $n = $null
    if ($d.DriveType -eq 'Fixed') { $n = $(if ($letter -eq $sys) { 'drive-system' } else { 'drive' }) } elseif ($d.DriveType -eq 'Removable') { $n = 'drive-usb' }
    if ($n) { Reg-Set "Software\Classes\Applications\Explorer.exe\Drives\$letter\DefaultIcon" '' (Ico $n) }
}
Reg-Set 'Software\Classes\Drive\DefaultIcon' '' (Ico 'drive')
# This PC, Recycle Bin, Network, your user folder (desktop and File Explorer)
foreach ($loc in 'Software\Microsoft\Windows\CurrentVersion\Explorer\CLSID', 'Software\Classes\CLSID') {
    Reg-Set "$loc\{20D04FE0-3AEA-1069-A2D8-08002B30309D}\DefaultIcon" '' (Ico 'thispc')
    Reg-Set "$loc\{645FF040-5081-101B-9F08-00AA002F954E}\DefaultIcon" '' (Ico 'bin-empty')
    Reg-Set "$loc\{645FF040-5081-101B-9F08-00AA002F954E}\DefaultIcon" 'empty' (Ico 'bin-empty')
    Reg-Set "$loc\{645FF040-5081-101B-9F08-00AA002F954E}\DefaultIcon" 'full' (Ico 'bin-full')
    Reg-Set "$loc\{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}\DefaultIcon" '' (Ico 'network')
    Reg-Set "$loc\{59031a47-3f72-44a7-89c5-5595fe6b30ee}\DefaultIcon" '' (Ico 'folder-user')
}
# file types that belong to Windows itself (a type is skipped when it does not exist on this PC)
$types = @{ 'txtfile' = 'file-txt'; 'CompressedFolder' = 'file-zip'; 'batfile' = 'file-bat'; 'cmdfile' = 'file-bat'; 'Microsoft.PowerShellScript.1' = 'file-ps1'; 'inifile' = 'file-ini'; 'regfile' = 'file-reg'; 'dllfile' = 'file-dll' }
$extFallback = @{ 'txtfile' = '.txt'; 'Microsoft.PowerShellScript.1' = '.ps1'; 'inifile' = '.ini' }
foreach ($t in $types.Keys) {
    $k = $HKCR.OpenSubKey($t)
    if ($k) { $k.Close(); Reg-Set "Software\Classes\$t\DefaultIcon" '' (Ico $types[$t]) }
    elseif ($extFallback.ContainsKey($t)) { Reg-Set ("Software\Classes\" + $extFallback[$t] + "\DefaultIcon") '' (Ico $types[$t]); Say ("file type $t not found: set the icon on the " + $extFallback[$t] + " extension instead") }
    else { Say "skipped file type $t (not present)" }
}
# personal folders
$folders = @(
    @([Environment]::GetFolderPath('Desktop'), 'folder-desktop'), @([Environment]::GetFolderPath('MyDocuments'), 'folder-documents'),
    @((Join-Path $env:USERPROFILE 'Downloads'), 'folder-downloads'), @([Environment]::GetFolderPath('MyPictures'), 'folder-pictures'),
    @([Environment]::GetFolderPath('MyMusic'), 'folder-music'), @([Environment]::GetFolderPath('MyVideos'), 'folder-videos'))
foreach ($f in $folders) {
    if (-not $f[0]) { continue }
    if ($f[0] -like '*\OneDrive*') { Say ("skipped $($f[0]) (it is synced by OneDrive; changing its icon file could fight with the sync)"); continue }
    Set-FolderIcon $f[0] (Ico $f[1])
}

if ($DryRun) { Say ("Dry run finished: {0} changes listed, nothing was changed." -f ($script:said | Where-Object { $_ -like 'would*' }).Count); return }
Save-Backup
Refresh-Shell (@($folders | ForEach-Object { $_[0] }))
Say ("Applied: {0} registry entries and {1} personal folders. Open File Explorer to see the new icons (sign out and in if some are slow to refresh)." -f $script:bk.Reg.Count, $script:bk.Ini.Count)
