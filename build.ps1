# Builds the installer: dist\DeskStudio-Setup-<version>.exe (one file anyone can run, no administrator rights).
#   build.ps1                 build
#   build.ps1 -SkipAssets     do not redraw the icon and the wallpaper pictures
# Only program files go in. Your own data stays out: settings, layouts, notes, to-do, weather, dock pins, logs, previews,
# backups, your logo and the icon-theme backup.
param([string]$Version = '1.0.0', [switch]$SkipAssets)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$csc = Join-Path $env:windir 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:windir 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
$ps = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'

# 1. pictures
if (-not $SkipAssets -or -not (Test-Path (Join-Path $root 'assets\app.ico'))) {
    & $ps -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'tools\make-assets.ps1')
    if ($LASTEXITCODE) { throw 'make-assets failed' }
}

# 2. the launcher
$ico = Join-Path $root 'assets\app.ico'
& $csc /nologo /target:winexe /optimize+ "/win32icon:$ico" "/out:$(Join-Path $root 'DeskStudio.exe')" (Join-Path $root 'launcher\DeskStudio.cs')
if ($LASTEXITCODE) { throw 'launcher did not compile' }

# 3. compiled parts: start each C# part once so bin\ holds the current DLLs (first start on a new PC is then quick)
foreach ($t in @(@('desk-wallpaper.ps1', '-Snapshot -Scene NightCamp'), @('desk-wallpaper.ps1', '-Snapshot -Scene Flow'))) {
    $tmp = Join-Path $env:TEMP ('ds-build-' + [guid]::NewGuid().ToString('N') + '.png')
    & $ps -NoProfile -ExecutionPolicy Bypass -Command "& '$(Join-Path $root $t[0])' $($t[1]) -SnapshotPath '$tmp'" | Out-Null
    Remove-Item $tmp -ErrorAction SilentlyContinue
}

# 4. stage the program files
$stage = Join-Path $env:TEMP ('ds-stage-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($stage)
function Put([string]$rel) {
    $src = Join-Path $root $rel
    if (-not (Test-Path -LiteralPath $src)) { throw "missing: $rel" }
    $dst = Join-Path $stage $rel
    [void][IO.Directory]::CreateDirectory((Split-Path $dst -Parent))
    Copy-Item -LiteralPath $src -Destination $dst
}
$scripts = 'desk.ps1', 'native.ps1', 'desk-widgets.ps1', 'widgets-extra.ps1', 'dashboard.ps1', 'studio.ps1', 'topbar.ps1', 'theme-minimal.ps1', 'theme-jarvis.ps1',
           'island-page.ps1', 'jarvis-page.ps1', 'taskbar-page.ps1', 'desk-island.ps1', 'desk-dock.ps1', 'desk-motion.ps1', 'desk-glass.ps1',
           'desk-wallpaper.ps1', 'desk-taskbar.ps1', 'desk-jarvis.ps1'
foreach ($s in $scripts) { Put $s }
Put 'DeskStudio.exe'
foreach ($a in 'app.ico', 'app-mark.png', 'app-mark-white.png') { Put "assets\$a" }
Get-ChildItem (Join-Path $root 'assets') -Filter 'wall-*.png' | ForEach-Object { Put ('assets\' + $_.Name) }
Put 'island\Island.cs'; Put 'jarvis\JarvisHud.cs'; Put 'motion\MotionEngine.cs'; Put 'wallpaper\NightScene.cs'; Put 'wallpaper\FlowScene.cs'
foreach ($f in 'IconArt.cs', 'apply-icons.ps1', 'make-icons.ps1') { Put "icon-theme\$f" }
Get-ChildItem (Join-Path $root 'icon-theme\icons') -Include '*.ico', 'sheet.png' -Recurse | ForEach-Object { Put ('icon-theme\icons\' + $_.Name) }
Get-ChildItem (Join-Path $root 'bin') -Filter '*.dll' | Where-Object { $_.Name -notlike '*.tmp.dll' } | ForEach-Object { Put ('bin\' + $_.Name) }
# this copy is the installed kind: settings go to %APPDATA%\Desk Studio
([ordered]@{ Name = 'Desk Studio'; Version = $Version; Installed = $true; Publisher = 'Desk Studio' } | ConvertTo-Json) | Set-Content (Join-Path $stage 'app.json') -Encoding ASCII
# safety: nothing personal may be in the package
$bad = Get-ChildItem $stage -Recurse -File | Where-Object { $_.Name -match '^(settings|layout.*|weather|todo|dock|dock-layout|island|jarvis|backup|icon-theme-backup)\.json$|\.log$|^notes\.txt$|^logo|preview|backup' }
if ($bad) { throw ('personal files in the package: ' + (($bad | ForEach-Object Name) -join ', ')) }

# 5. zip and the installer
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = Join-Path $env:TEMP 'payload.zip'
if (Test-Path $zip) { Remove-Item $zip }
[IO.Compression.ZipFile]::CreateFromDirectory($stage, $zip, [IO.Compression.CompressionLevel]::Optimal, $false)
$dist = Join-Path $root 'dist'; [void][IO.Directory]::CreateDirectory($dist)
$out = Join-Path $dist "DeskStudio-Setup-$Version.exe"
$fw = Split-Path $csc -Parent
$mark = Join-Path $root 'assets\app-mark.png'
& $csc /nologo /target:winexe /optimize+ "/win32icon:$ico" "/r:$(Join-Path $fw 'System.IO.Compression.dll')" /r:System.Windows.Forms.dll /r:System.Drawing.dll `
    "/resource:$zip,payload.zip" "/resource:$mark,mark.png" "/out:$out" (Join-Path $root 'setup\Setup.cs')
if ($LASTEXITCODE) { throw 'setup did not compile' }
Remove-Item $zip; Remove-Item $stage -Recurse -Force

# 6. fingerprints: publish these next to the download so anyone can check that the file they got is the file you built
$sums = Join-Path $dist 'SHA256SUMS.txt'
$lines = foreach ($f in Get-ChildItem $dist -Filter 'DeskStudio-Setup-*.exe') { (Get-FileHash $f.FullName -Algorithm SHA256).Hash.ToLowerInvariant() + '  ' + $f.Name }
[IO.File]::WriteAllText($sums, (($lines -join "`n") + "`n"), (New-Object Text.UTF8Encoding($false)))
"Built $out ($([Math]::Round((Get-Item $out).Length / 1MB, 2)) MB)"
"SHA-256: $((Get-FileHash $out -Algorithm SHA256).Hash.ToLowerInvariant())  (all fingerprints are in dist\SHA256SUMS.txt)"
