# Shared start-up helpers (dot-sourced by the desk apps).
# The C# parts are compiled once and kept in the bin folder, so later starts only load them (compiling costs a second or more).

# ---- where things live. Installed (app.json says so): program in %LOCALAPPDATA%\Programs\<name>, your settings in %APPDATA%\<name>.
#      Run from a plain folder (development copy): settings sit next to the scripts, as before.
$AppDir = $PSScriptRoot
$AppInfo = @{ Name = 'Desk Studio'; Version = '1.0.1'; Installed = $false; Publisher = 'Desk Studio' }
$appJson = Join-Path $AppDir 'app.json'
if (Test-Path $appJson) { try { $j = Get-Content $appJson -Raw | ConvertFrom-Json; foreach ($p in $j.PSObject.Properties) { $AppInfo[$p.Name] = $p.Value } } catch { } }
$DataDir = $(if ($AppInfo.Installed) { Join-Path ([Environment]::GetFolderPath('ApplicationData')) $AppInfo.Name } else { $AppDir })
if (-not (Test-Path $DataDir)) { [void][IO.Directory]::CreateDirectory($DataDir) }

# starts another part of the app hidden (no console window flashes up)
function Start-DeskScript([string]$file, [string]$arguments = '') {
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
    $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $AppDir $file) + '" ' + $arguments
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.WorkingDirectory = $AppDir
    [void][Diagnostics.Process]::Start($psi)
}

function Set-DeskPriority {      # the sign-in tasks start programs below normal priority, which makes them react late on a busy PC
    try { $p = [Diagnostics.Process]::GetCurrentProcess(); if ($p.PriorityClass -eq 'BelowNormal' -or $p.PriorityClass -eq 'Idle') { $p.PriorityClass = 'Normal' } } catch { }
}

# returns the path of the compiled DLL for this source (compiling it first when the source changed), or $null when it cannot be cached
function Get-NativeDll([string]$name, [string]$source, [string[]]$refs) {
    try {
        $dir = Join-Path $PSScriptRoot 'bin'
        $sha = [Security.Cryptography.SHA1]::Create()
        $hash = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($source + '|' + ($refs -join ';')))) -replace '-', '').Substring(0, 12)
        $sha.Dispose()
        $dll = Join-Path $dir "$name-$hash.dll"
        if (Test-Path $dll) { return $dll }
        [void][IO.Directory]::CreateDirectory($dir)
        $tmp = Join-Path $dir "$name-$hash-$PID.tmp.dll"
        $cp = New-Object System.CodeDom.Compiler.CompilerParameters
        $cp.OutputAssembly = $tmp; $cp.GenerateInMemory = $false; $cp.CompilerOptions = '/optimize+'
        foreach ($r in $refs) { [void]$cp.ReferencedAssemblies.Add($r) }
        $res = (New-Object Microsoft.CSharp.CSharpCodeProvider).CompileAssemblyFromSource($cp, $source)
        if ($res.Errors.HasErrors) { throw ('did not compile: ' + (($res.Errors | ForEach-Object { 'line {0}: {1}' -f $_.Line, $_.ErrorText }) -join '; ')) }
        Move-Item -LiteralPath $tmp -Destination $dll -Force
        Get-ChildItem $dir -Filter "$name-*.dll" | Where-Object { $_.FullName -ne $dll } | ForEach-Object { try { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop } catch { } }
        $dll
    } catch {
        if ("$_" -like '*did not compile*') { throw }
        $null
    }
}

# makes the types in $source usable from PowerShell
function Import-Native([string]$name, [string]$source, [string[]]$refs) {
    $dll = Get-NativeDll $name $source $refs
    if ($dll) { Add-Type -Path $dll }
    else { Add-Type -TypeDefinition $source -ReferencedAssemblies $refs }
}
