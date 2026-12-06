# Desk Island: a Dynamic Island at the top of the screen. Original code.
# Normal user program: no admin, no registry writes, nothing recorded or sent anywhere. It reads what Windows already knows:
# the current media session, the volume (main and per app, the same numbers the Windows Volume Mixer shows), battery, network up/down,
# and that "something was copied" (never the content).
# The widgets start and stop it (settings.json "Island"); it can also be run on its own.
#
#   desk-island.ps1             start (a second launch does nothing)
#   desk-island.ps1 -Stop       stop it
#   desk-island.ps1 -Snapshot   draw a preview image (island\preview.png) and exit
#   desk-island.ps1 -Test       self-test: compile and ask Windows about media and volume, then exit
param([switch]$Stop, [switch]$Snapshot, [switch]$Test, [int]$Seconds = 0)
$ErrorActionPreference = 'Stop'

if ($Stop) {
    try { $h = [Threading.EventWaitHandle]::OpenExisting('DeskIsland.Stop'); [void]$h.Set(); 'Stop signal sent.' }
    catch { 'The island is not running.' }
    return
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
. (Join-Path $PSScriptRoot 'native.ps1')
$logFile = Join-Path $DataDir 'desk-island.log'
Set-DeskPriority

# compiled with the C# compiler that is part of Windows (Add-Type cannot reference the Windows media metadata files)
function Import-Island {
    $wm = "$env:windir\System32\WinMetadata"; $gac = "$env:windir\Microsoft.NET\assembly\GAC_MSIL"
    $refs = @("$wm\Windows.Foundation.winmd", "$wm\Windows.Media.winmd", "$wm\Windows.Storage.winmd",
        (Get-ChildItem "$gac\System.Runtime" -Recurse -Filter System.Runtime.dll | Select-Object -First 1).FullName,
        (Get-ChildItem "$gac\System.Runtime.InteropServices.WindowsRuntime" -Recurse -Filter *.dll | Select-Object -First 1).FullName,
        [Windows.Window].Assembly.Location, [Windows.UIElement].Assembly.Location, [Windows.Point].Assembly.Location, [Xaml.XamlReader].Assembly.Location,
        'System.dll', 'System.Core.dll', 'System.Drawing.dll')
    $code = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'island\Island.cs'))
    $dll = Get-NativeDll 'island' $code $refs
    if ($dll) { return [Reflection.Assembly]::LoadFrom($dll).GetType('Island', $true) }
    $cp = New-Object System.CodeDom.Compiler.CompilerParameters
    $cp.GenerateInMemory = $true
    foreach ($r in $refs) { [void]$cp.ReferencedAssemblies.Add($r) }
    $res = (New-Object Microsoft.CSharp.CSharpCodeProvider).CompileAssemblyFromSource($cp, $code)
    if ($res.Errors.HasErrors) { throw ('Island.cs did not compile: ' + (($res.Errors | ForEach-Object { 'line {0}: {1}' -f $_.Line, $_.ErrorText }) -join '; ')) }
    $res.CompiledAssembly.GetType('Island', $true)
}

$cfgFile = Join-Path $DataDir 'island.json'
function Get-ICfg {
    $c = @{ OverApps = 'tuck'; Volume = $true; Copied = $true; Track = $true; Swipe = $true; PageNow = $true; PageToday = $true; PageMixer = $true; PageQuick = $true }
    if (Test-Path $cfgFile) { try { $j = Get-Content $cfgFile -Raw | ConvertFrom-Json; foreach ($k in @($c.Keys)) { if ($null -ne $j.$k) { $c[$k] = $j.$k } } } catch { } }
    $c
}

# the open island's screens, as the comma list the island wants (at least one stays on)
function Get-PageCsv($c) {
    $p = @(); foreach ($k in 'Now', 'Today', 'Mixer', 'Quick') { if ($c."Page$k") { $p += $k.ToLower() } }
    if ($p.Count -eq 0) { $p = @('now') }
    $p -join ','
}

if ($Test) { $t = Import-Island; $t.GetMethod('Probe').Invoke($null, @(5000)); return }
if ($Snapshot) {
    $t = Import-Island; $out = Join-Path $PSScriptRoot 'island\preview.png'
    [void]$t.GetMethod('RenderPng').Invoke($null, @([string]$out)); "Preview written to $out"; return
}

$mutex = New-Object Threading.Mutex -ArgumentList $false, 'DeskIsland.Single'
try { $got = $mutex.WaitOne(4000) } catch [Threading.AbandonedMutexException] { $got = $true }      # a short wait: during a restart the old one is still leaving
if (-not $got) { 'The island is already running.'; return }
try {
    $stopEvt = New-Object Threading.EventWaitHandle -ArgumentList $false, ([Threading.EventResetMode]::ManualReset), 'DeskIsland.Stop'
    [void]$stopEvt.Reset()                                   # a stop signal meant for the previous one
    $type = Import-Island
    $app = New-Object Windows.Application
    $app.ShutdownMode = 'OnExplicitShutdown'
    $island = [Activator]::CreateInstance($type)
    $island.BaseDir = $PSScriptRoot; $island.LogPath = $logFile
    $c = Get-ICfg
    $island.OverApps = [string]$c.OverApps; $island.ShowVolume = [bool]$c.Volume; $island.ShowCopied = [bool]$c.Copied; $island.ShowTrack = [bool]$c.Track
    $island.PageList = (Get-PageCsv $c); $island.Swipe = [bool]$c.Swipe
    $island.Begin()
    $script:stamp = $(if (Test-Path $cfgFile) { (Get-Item $cfgFile).LastWriteTimeUtc } else { [DateTime]::MinValue })
    $started = Get-Date
    $timer = New-Object Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(700)
    $timer.Add_Tick({
        try {
            if ($stopEvt.WaitOne(0) -or ($Seconds -gt 0 -and ((Get-Date) - $started).TotalSeconds -ge $Seconds)) { $app.Shutdown() }
            if (Test-Path $cfgFile) {                                    # the dashboard changed a switch
                $s = (Get-Item $cfgFile).LastWriteTimeUtc
                if ($s -ne $script:stamp) { $script:stamp = $s; $n = Get-ICfg; $island.Settings([string]$n.OverApps, [bool]$n.Volume, [bool]$n.Copied, [bool]$n.Track, (Get-PageCsv $n), [bool]$n.Swipe) }
            }
        } catch { Add-Content $logFile ("{0:s} {1}" -f (Get-Date), $_) }
    })
    $timer.Start()
    [void]$app.Run()
    $timer.Stop()
    try { $island.End() } catch { }
} catch {
    Add-Content $logFile ("{0:s} {1}" -f (Get-Date), $_)
    throw
} finally { $mutex.ReleaseMutex() }
