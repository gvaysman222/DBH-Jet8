$ErrorActionPreference="Stop"
Push-Location -LiteralPath $PSScriptRoot
try {
$active=Get-Process | Where-Object ProcessName -Match 'PathOfExile|Deadlock|Citadel|Steam$'
if($active | Where-Object ProcessName -Match 'PathOfExile|Deadlock|Citadel'){throw 'Запущена другая игра.'}
& .\build.ps1
$proc=Start-Process -FilePath (Join-Path $PSScriptRoot 'dist\Jet8.exe') -ArgumentList '--self-test' -WindowStyle Hidden -Wait -PassThru
if($proc.ExitCode){throw 'Ошибка проверки окна'}
$dir=Join-Path $PSScriptRoot 'dist\test'
$fx=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$src=Get-Content src\Core.cs -Raw
$hash=[BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([byte[]]@())).Replace('-','')
($src -replace 'const string (UE|Proxy)="[A-F0-9]+"',('const string $1="'+$hash+'"')) | Set-Content "$dir\Mock.cs" -Encoding utf8BOM
& $fx /nologo /optimize+ /platform:x64 /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll /r:System.Security.dll /resource:src\public.xml,public.xml "/out:$dir\Verify.exe" src\Install.cs "$dir\Mock.cs" src\Verify.cs
if($LASTEXITCODE){throw 'Ошибка компиляции теста'}
& "$dir\Verify.exe"
if($LASTEXITCODE){throw 'Ошибка теста установщика'}
} finally { Pop-Location }
