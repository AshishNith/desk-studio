# Draws the macOS-style icon set into icons\*.ico and a preview sheet (icons\sheet.png). No system changes.
param([string]$Color = 'Blue')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
Add-Type -ReferencedAssemblies PresentationCore, PresentationFramework, WindowsBase, System.Xaml -Path (Join-Path $PSScriptRoot 'IconArt.cs')
$out = Join-Path $PSScriptRoot 'icons'
New-Item -ItemType Directory -Force $out | Out-Null
[IconArt]::SetFolderColor($Color)
[IconArt]::WriteAll($out)
[IconArt]::Sheet((Join-Path $out 'sheet.png'))
"{0} icons written to {1}" -f @(Get-ChildItem $out -Filter *.ico).Count, $out
