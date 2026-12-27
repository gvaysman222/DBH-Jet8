[CmdletBinding()]
param(
    [string]$Game = 'E:\SteamLibrary\steamapps\common\Drive Beyond Horizons',
    [string]$Repo = 'gvaysman222/DBH-Jet8',
    [string]$Launcher = (Join-Path $PSScriptRoot 'dist\Jet8.exe'),
    [switch]$PrepareOnly
)
$ErrorActionPreference = 'Stop'
$active = Get-Process | Where-Object ProcessName -Match 'PathOfExile|Deadlock|Citadel|Steam$'
if ($active | Where-Object ProcessName -Match 'PathOfExile|Deadlock|Citadel') { throw 'Запущена другая игра.' }
$src = Join-Path $PSScriptRoot 'src'
$fx = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$base = Join-Path ([IO.Path]::GetTempPath()) ('Jet8Updater-' + [Guid]::NewGuid().ToString('N'))
$core = $base + '.dll'
$out = $base + '.exe'
$common = @('/nologo','/optimize+','/platform:x64','/r:System.IO.Compression.dll','/r:System.IO.Compression.FileSystem.dll','/r:System.Security.dll')
try {
    if ($PrepareOnly -and !$PSBoundParameters.ContainsKey('Launcher')) {
        # Use only the installer sources and the verification key. No UI,
        # managed game installation, downloads or private signing material.
        & $fx @common '/target:library' "/out:$core" "/resource:$src\public.xml,public.xml" "$src\Core.cs" "$src\Install.cs"
        if ($LASTEXITCODE) {throw 'Не удалось собрать модуль установки.'}
        $inputExe = $core
    } else {
        $inputExe = (Resolve-Path -LiteralPath $Launcher).Path
    }
    $mode = 'dry'
    if (!$PrepareOnly) {
        $Game = (Resolve-Path -LiteralPath $Game).Path
        $mode = 'online'
    }
    & $fx @common '/target:exe' "/out:$out" "$src\Latest.cs"
    if ($LASTEXITCODE) {throw 'Не удалось собрать проверку.'}
    & $out $inputExe $Game $Repo $mode
    if ($LASTEXITCODE) {throw 'Проверка установки не пройдена.'}
} catch {
    throw 'Проверка установки не пройдена.'
} finally {
    foreach ($file in @($out,$core)) {
        if (Test-Path -LiteralPath $file -PathType Leaf) {
            Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
        }
    }
}
