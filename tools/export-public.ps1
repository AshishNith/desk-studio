# Copies only the program source into the public repository folder (default: ..\desk-studio-public) and checks that nothing personal came along.
# Your settings, layouts, notes, logo, icon-theme backup, previews, old backups and logs are never copied.
# The documents in the public folder (README, LICENSE, docs, .github) are left alone; only the program files are replaced.
#   tools\export-public.ps1 [-Target <folder>]
param([string]$Target)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
if (-not $Target) { $Target = Join-Path (Split-Path $root -Parent) 'desk-studio-public' }
[void][IO.Directory]::CreateDirectory($Target)

$files = @(
    'build.ps1', 'desk.ps1', 'native.ps1', 'desk-widgets.ps1', 'widgets-extra.ps1', 'dashboard.ps1', 'studio.ps1', 'topbar.ps1',
    'theme-minimal.ps1', 'theme-jarvis.ps1', 'island-page.ps1', 'jarvis-page.ps1', 'taskbar-page.ps1',
    'desk-island.ps1', 'desk-dock.ps1', 'desk-motion.ps1', 'desk-glass.ps1', 'desk-wallpaper.ps1', 'desk-taskbar.ps1', 'desk-jarvis.ps1',
    'launcher\DeskStudio.cs', 'setup\Setup.cs', 'tools\make-assets.ps1', 'tools\export-public.ps1',
    'island\Island.cs', 'jarvis\JarvisHud.cs', 'motion\MotionEngine.cs', 'wallpaper\NightScene.cs', 'wallpaper\FlowScene.cs',
    'icon-theme\IconArt.cs', 'icon-theme\apply-icons.ps1', 'icon-theme\make-icons.ps1'
)
$globs = @(
    @{ Dir = 'assets'; Filter = 'app.ico' }, @{ Dir = 'assets'; Filter = 'app-mark*.png' }, @{ Dir = 'assets'; Filter = 'wall-*.png' },
    @{ Dir = 'icon-theme\icons'; Filter = '*.ico' }, @{ Dir = 'icon-theme\icons'; Filter = 'sheet.png' }
)
# program folders are replaced as a whole so a file deleted here disappears there too
foreach ($d in 'launcher', 'setup', 'tools', 'island', 'jarvis', 'motion', 'wallpaper', 'icon-theme', 'assets') {
    $p = Join-Path $Target $d
    if (Test-Path $p) { Remove-Item $p -Recurse -Force }
}
foreach ($f in 'build.ps1', 'desk.ps1', 'native.ps1') { $p = Join-Path $Target $f; if (Test-Path $p) { Remove-Item $p -Force } }

function Copy-Clean([string]$src, [string]$dst) {
    [void][IO.Directory]::CreateDirectory((Split-Path $dst -Parent))
    Copy-Item -LiteralPath $src -Destination $dst
}
foreach ($rel in $files) {
    $src = Join-Path $root $rel
    if (-not (Test-Path -LiteralPath $src)) { throw "missing: $rel" }
    Copy-Clean $src (Join-Path $Target $rel)
}
foreach ($g in $globs) {
    $items = Get-ChildItem (Join-Path $root $g.Dir) -Filter $g.Filter -File
    if (-not $items) { throw "nothing matched $($g.Dir)\$($g.Filter)" }
    foreach ($i in $items) { Copy-Clean $i.FullName (Join-Path $Target ($g.Dir + '\' + $i.Name)) }
}

# one demo string in the clipboard preview carried a real-looking address: make it generic (byte-exact, keeps BOM and line endings)
$lat1 = [Text.Encoding]::GetEncoding(28591)
$we = Join-Path $Target 'widgets-extra.ps1'
$txt = $lat1.GetString([IO.File]::ReadAllBytes($we))
[IO.File]::WriteAllBytes($we, $lat1.GetBytes($txt.Replace('ranjan@example.com', 'name@example.com')))

# safety: no personal marker may be in the program files
$bad = @()
$pat = 'ranja|ashish|AIza[0-9A-Za-z_-]{20,}|@gmail\.|C:\\Users\\[A-Za-z0-9._-]+\\(Downloads|Music|Videos)'
foreach ($f in (Get-ChildItem $Target -Recurse -File | Where-Object { $_.Extension -in '.ps1', '.cs', '.cmd', '.json', '.txt' })) {
    if ($f.FullName -like (Join-Path $Target 'docs\*') -or $f.Name -in 'export-public.ps1') { continue }
    $t = $lat1.GetString([IO.File]::ReadAllBytes($f.FullName))
    if ($t -match $pat) { $bad += $f.FullName.Substring($Target.Length + 1) }
}
if ($bad) { throw ('personal text found in: ' + ($bad -join ', ')) }
$n = (Get-ChildItem $Target -Recurse -File | Where-Object { $_.FullName -notlike '*\.git\*' }).Count
"Exported to $Target ($n files). No personal markers found."
