# Desk Studio controller: starts, stops and restarts the parts of the app, and does the install / uninstall bookkeeping.
# DeskStudio.exe passes its command here. Normal user program: no admin rights, only your own user's settings.
#
#   desk.ps1 -Open        start the app if needed and open the customizer (what the Start menu shortcut does)
#   desk.ps1 -Startup     at sign-in: start the widgets and every part switched on under "Start at sign-in"
#   desk.ps1 -Restart     restart the widgets (add -Open to reopen the customizer afterwards)
#   desk.ps1 -StopAll     stop every part; each one puts back what it changed (taskbar, window animations, app glass)
#   desk.ps1 -Install     after Setup copied the files: start-at-sign-in task, Start menu entry, Apps & features entry
#   desk.ps1 -Uninstall   undo everything and remove the app (asks first)
#   desk.ps1 -EnableStartup / -DisableStartup    switch the start-at-sign-in task on or off (the app's About page)
param([switch]$Open, [switch]$Startup, [switch]$Restart, [switch]$StopAll, [switch]$Install, [switch]$Uninstall, [switch]$EnableStartup, [switch]$DisableStartup,
      [switch]$NoAutoStart, [switch]$DesktopIcon, [string]$ImportFrom, [switch]$Quiet)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'native.ps1')
$log = Join-Path $DataDir 'desk-studio.log'
function Note([string]$t) { try { Add-Content -Path $log -Value ("{0:s} {1}" -f (Get-Date), $t) } catch { } }

# name, script, stop signal
$parts = [ordered]@{
    Widgets   = @('desk-widgets.ps1', 'DeskWidgets.Stop')
    Dock      = @('desk-dock.ps1', 'DeskDock.Stop')
    Motion    = @('desk-motion.ps1', 'DeskMotion.Stop')
    Glass     = @('desk-glass.ps1', 'DeskGlass.Stop')
    Wallpaper = @('desk-wallpaper.ps1', 'DeskWallpaper.Stop')
    Taskbar   = @('desk-taskbar.ps1', 'DeskTaskbar.Stop')
    Jarvis    = @('desk-jarvis.ps1', 'DeskJarvis.Stop')
    Island    = @('desk-island.ps1', 'DeskIsland.Stop')
}
$taskName = 'Desk Studio'
$legacyTasks = 'DeskWidgets', 'DeskDock', 'DeskMotion', 'DeskGlass', 'DeskJarvis', 'DeskWallpaper', 'DeskTaskbar'

function Test-Running([string]$evt) { try { $h = [Threading.EventWaitHandle]::OpenExisting($evt); $h.Dispose(); $true } catch { $false } }
function Stop-Part([string]$name) { try { $h = [Threading.EventWaitHandle]::OpenExisting($parts[$name][1]); [void]$h.Set(); $h.Dispose() } catch { } }
function Wait-Gone([string[]]$names, [int]$seconds = 10) {
    $until = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $until) { if (-not @($names | Where-Object { Test-Running $parts[$_][1] }).Count) { return $true }; Start-Sleep -Milliseconds 250 }
    $false
}
function Get-Settings { $f = Join-Path $DataDir 'settings.json'; if (Test-Path $f) { try { return (Get-Content $f -Raw | ConvertFrom-Json) } catch { } }; $null }

function Start-Chosen {          # the parts switched on in the app (settings AutoStart)
    $s = Get-Settings
    foreach ($n in 'Dock', 'Motion', 'Glass', 'Wallpaper', 'Taskbar', 'Jarvis') {
        $want = ($s -and $s.AutoStart -and $s.AutoStart.$n -eq $true) -or ($n -eq 'Jarvis' -and $s -and $s.Theme -eq 'Jarvis')    # the Jarvis look needs its HUD
        if ($want -and -not (Test-Running $parts[$n][1])) { Start-DeskScript $parts[$n][0]; Note "started $n" }
    }
}
if ($Open) {
    if (Test-Running 'DeskWidgets.Stop') { try { $h = [Threading.EventWaitHandle]::OpenExisting('DeskWidgets.Dashboard'); [void]$h.Set() } catch { } }
    else { Start-DeskScript 'desk-widgets.ps1' '-Dashboard'; Start-Chosen }          # not running yet (just installed or updated, or stopped)
    return
}
if ($Startup) {
    $s = Get-Settings
    if (-not ($s -and $s.AutoStart -and $s.AutoStart.Widgets -eq $false)) { Start-DeskScript 'desk-widgets.ps1' }
    Start-Chosen
    return
}
if ($Restart) {
    Stop-Part 'Widgets'
    [void](Wait-Gone @('Widgets', 'Island') 10)
    Start-DeskScript 'desk-widgets.ps1' $(if ($Open) { '-Dashboard' } else { '' })
    return
}
if ($StopAll) {
    foreach ($n in $parts.Keys) { Stop-Part $n }
    if (-not (Wait-Gone @($parts.Keys) 12)) { Note 'some parts were still running after 12 seconds' }
    return
}

# ---------------------------------------------------------------- install / uninstall bookkeeping
$startMenu = Join-Path ([Environment]::GetFolderPath('Programs')) ($AppInfo.Name + '.lnk')
$desktopLnk = Join-Path ([Environment]::GetFolderPath('Desktop')) ($AppInfo.Name + '.lnk')
$uninstKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\DeskStudio'
$exe = Join-Path $AppDir 'DeskStudio.exe'
function New-Shortcut([string]$path, [string]$arguments, [string]$desc) {
    $sh = New-Object -ComObject WScript.Shell; $l = $sh.CreateShortcut($path)
    $l.TargetPath = $exe; $l.Arguments = $arguments; $l.WorkingDirectory = $AppDir; $l.IconLocation = "$exe,0"; $l.Description = $desc; $l.Save()
}
function Register-SignIn {
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $action = New-ScheduledTaskAction -Execute $exe -Argument '--startup' -WorkingDirectory $AppDir
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user; $trigger.Delay = 'PT1S'
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -Priority 4 -MultipleInstances IgnoreNew
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Description "Starts $($AppInfo.Name) when you sign in. Turn it off in the app (About) or in Task Manager." -Force | Out-Null
}

if ($EnableStartup) { Register-SignIn; Note 'start at sign-in: on'; 'on'; return }
if ($DisableStartup) { Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue; Note 'start at sign-in: off'; 'off'; return }

if ($Install) {
    # an earlier copy (the scripts before Desk Studio had an installer): stop it, bring its settings over, remove its sign-in tasks
    foreach ($n in $parts.Keys) { Stop-Part $n }
    [void](Wait-Gone @($parts.Keys) 12)
    $old = $ImportFrom
    if (-not $old) {
        foreach ($t in $legacyTasks) {
            $task = Get-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue
            if ($task) { $m = [regex]::Match([string]$task.Actions[0].Arguments, '"([^"]+)\\launch[^"\\]*\.vbs"'); if ($m.Success -and -not $old) { $old = $m.Groups[1].Value } }
        }
    }
    if ($old -and (Test-Path $old) -and ($old -ne $DataDir)) {
        $copied = 0
        foreach ($f in 'settings.json', 'layout.json', 'layout-minimal.json', 'weather.json', 'notes.txt', 'todo.json', 'dock.json', 'island.json', 'jarvis.json', 'logo.png', 'icon-theme-backup.json') {
            $src = Join-Path $old $f; $dst = Join-Path $DataDir $f
            if ((Test-Path $src) -and -not (Test-Path $dst)) { Copy-Item $src $dst; $copied++ }
        }
        $ib = Join-Path $old 'icon-theme\backup.json'; $dst = Join-Path $DataDir 'icon-theme-backup.json'
        if ((Test-Path $ib) -and -not (Test-Path $dst)) { Copy-Item $ib $dst; $copied++ }
        Note "imported $copied settings files from $old"
    }
    foreach ($t in $legacyTasks) { Unregister-ScheduledTask -TaskName $t -Confirm:$false -ErrorAction SilentlyContinue }
    if (-not $NoAutoStart) { Register-SignIn } else { Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue }
    New-Shortcut $startMenu '' 'Customize your Windows desktop'
    if ($DesktopIcon) { New-Shortcut $desktopLnk '' 'Customize your Windows desktop' }
    $size = [int]((Get-ChildItem $AppDir -Recurse -File | Measure-Object Length -Sum).Sum / 1KB)
    New-Item -Path $uninstKey -Force | Out-Null
    $vals = @{ DisplayName = $AppInfo.Name; DisplayVersion = [string]$AppInfo.Version; Publisher = [string]$AppInfo.Publisher; DisplayIcon = "$exe,0"
               InstallLocation = $AppDir; UninstallString = "`"$exe`" --uninstall"; QuietUninstallString = "`"$exe`" --uninstall --quiet"; InstallDate = (Get-Date).ToString('yyyyMMdd') }
    foreach ($k in $vals.Keys) { Set-ItemProperty -Path $uninstKey -Name $k -Value $vals[$k] }
    foreach ($k in 'NoModify', 'NoRepair') { New-ItemProperty -Path $uninstKey -Name $k -Value 1 -PropertyType DWord -Force | Out-Null }
    New-ItemProperty -Path $uninstKey -Name 'EstimatedSize' -Value $size -PropertyType DWord -Force | Out-Null
    Note "installed $($AppInfo.Version) in $AppDir (data in $DataDir)"
    'installed'
    return
}

if ($Uninstall) {
    Add-Type -AssemblyName PresentationFramework
    if (-not $Quiet) {
        $a = [Windows.MessageBox]::Show("Remove $($AppInfo.Name) from this PC?`n`nEverything it changed is put back first: taskbar, window animations, app glass and the icon theme.", "Uninstall $($AppInfo.Name)", 'YesNo', 'Question')
        if ($a -ne 'Yes') { return }
    }
    foreach ($n in $parts.Keys) { Stop-Part $n }
    [void](Wait-Gone @($parts.Keys) 12)
    # icon theme: put the original icons back
    $ib = Join-Path $DataDir 'icon-theme-backup.json'
    if (Test-Path $ib) { try { & (Join-Path $AppDir 'icon-theme\apply-icons.ps1') -Restore | Out-Null } catch { Note "icon restore: $_" } }
    $mr = Join-Path $AppDir 'desk-motion.ps1'
    if (Test-Path (Join-Path $DataDir 'motion-recovery.txt')) { try { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $mr -Recover | Out-Null } catch { } }
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
    foreach ($t in $legacyTasks) { Unregister-ScheduledTask -TaskName $t -Confirm:$false -ErrorAction SilentlyContinue }
    foreach ($l in $startMenu, $desktopLnk) { if (Test-Path $l) { Remove-Item $l -Force } }
    if (Test-Path $uninstKey) { Remove-Item $uninstKey -Recurse -Force }
    $keep = $true
    if (-not $Quiet) { $keep = ([Windows.MessageBox]::Show("Keep your settings (widget layout, notes, to-do, weather city) in case you install again?", "Uninstall $($AppInfo.Name)", 'YesNo', 'Question') -eq 'Yes') }
    # the program folder is removed a few seconds after this window closes (a running file cannot delete itself)
    if ($AppInfo.Installed) {
        $cmd = 'ping -n 4 127.0.0.1 >nul & rmdir /s /q "' + $AppDir + '"'
        if (-not $keep) { $cmd += ' & rmdir /s /q "' + $DataDir + '"' }
        $psi = New-Object Diagnostics.ProcessStartInfo 'cmd.exe', ('/c ' + $cmd); $psi.CreateNoWindow = $true; $psi.UseShellExecute = $false; $psi.WorkingDirectory = $env:TEMP
        [void][Diagnostics.Process]::Start($psi)
    }
    if (-not $Quiet) { [void][Windows.MessageBox]::Show("$($AppInfo.Name) has been removed.", "Uninstall $($AppInfo.Name)") }
    return
}
'Use -Open, -Startup, -Restart, -StopAll, -Install or -Uninstall.'
