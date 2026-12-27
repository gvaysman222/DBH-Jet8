param([string]$Repo = 'gvaysman222/DBH-Jet8')
$ErrorActionPreference = "Stop"
Push-Location -LiteralPath $PSScriptRoot
try {
if ($Repo -and $Repo -notmatch '^[a-zA-Z0-9_-]+/[a-zA-Z0-9_.-]+$') {throw 'Expected owner/repository'}
$fx = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$c = Join-Path $fx 'csc.exe'
$common = @('/nologo','/optimize+','/platform:x64','/r:System.IO.Compression.dll','/r:System.IO.Compression.FileSystem.dll','/r:System.Security.dll')
New-Item -ItemType Directory -Path dist -Force | Out-Null
if (!(Test-Path src\public.xml)) {
    & $c @common /target:exe /out:dist\Jet8-Pack.exe src\Pack.cs src\Core.cs
    if ($LASTEXITCODE) {throw 'Compile key tool'}
    & .\dist\Jet8-Pack.exe key
    if ($LASTEXITCODE) {throw 'Key generation'}
}
& $c @common /target:exe /out:dist\Jet8-Pack.exe /resource:src\public.xml,public.xml src\Pack.cs src\Core.cs
if ($LASTEXITCODE) {throw 'Compile packer'}
if (!(Test-Path src\App.cs)) {return}
[IO.File]::WriteAllText("$PSScriptRoot\dist\source.txt",$Repo)
& $c @common /target:winexe /out:dist\Jet8.exe /r:System.Xaml.dll /r:System.Windows.Forms.dll "/r:$fx\WPF\WindowsBase.dll" "/r:$fx\WPF\PresentationFramework.dll" "/r:$fx\WPF\PresentationCore.dll" /resource:src\public.xml,public.xml /resource:src\Layout.xaml,Layout /resource:dist\source.txt,source /win32icon:src\jet8.ico src\App.cs src\LauncherLog.cs src\Install.cs src\Test.cs src\Core.cs
if ($LASTEXITCODE) {throw 'Compile launcher'}
Write-Output "Ready: $PSScriptRoot\dist\Jet8.exe"
} finally { Pop-Location }

