@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "COSMOS_REPAIR_SELF=%~f0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "$f=[IO.File]::ReadAllText($env:COSMOS_REPAIR_SELF);$m=[regex]::Match($f,'(?m)^### COSMOS_REPAIR_SCRIPT ###\r?\n');if(-not $m.Success){throw 'Repair script marker missing.'};& ([scriptblock]::Create($f.Substring($m.Index+$m.Length)))"
exit /b %ERRORLEVEL%
### COSMOS_REPAIR_SCRIPT ###
#Requires -Version 5.1
# One-time repair: install the fixed startup scripts before invoking the old launcher.
[CmdletBinding()]
param([string]$Repository = 'C:\OSDev\Cosmos-Git', [string]$Package = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repairDir = Split-Path -Parent $env:COSMOS_REPAIR_SELF
$version = '0.0.92'
Write-Host '[COSMOS] Calling BAT: RepairCosmos-0-0-92.bat' -ForegroundColor Cyan
Write-Host ('[COSMOS] Recovery ZIP version: ' + $version) -ForegroundColor Cyan
if (-not (Test-Path -LiteralPath $Repository -PathType Container)) { throw "Cosmos repository not found: $Repository" }
$Repository = [IO.Path]::GetFullPath($Repository)
if (-not (Test-Path -LiteralPath (Join-Path $Repository 'cosmos.slnx') -PathType Leaf)) { throw "Not the Cosmos repository: $Repository" }
if ([string]::IsNullOrWhiteSpace($Package)) {
    $dirs = @($repairDir, (Join-Path $env:USERPROFILE 'Documents\Downloads'), (Join-Path $env:USERPROFILE 'Downloads')) | Select-Object -Unique
    foreach ($dir in $dirs) {
        $candidate = Join-Path $dir 'Cosmos-0-0-92.zip'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $Package = $candidate; break }
    }
}
if (-not (Test-Path -LiteralPath $Package -PathType Leaf)) { throw "Cannot find Cosmos-0-0-92.zip. Keep the ZIP in Downloads or alongside this repair script." }
Write-Host ('[COSMOS] Selected ZIP: ' + [IO.Path]::GetFileName($Package))
Write-Host ('[COSMOS] ZIP location: ' + [IO.Path]::GetFullPath($Package))
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($Package)
try {
    $entry = $archive.GetEntry('cosmos-update.json')
    if ($null -eq $entry) { throw 'ZIP manifest missing.' }
    $reader = [IO.StreamReader]::new($entry.Open())
    try { $meta = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
    if ([string]$meta.version -ne $version -or [string]$meta.product -ne 'Cosmos Gen3 Multi-Kernel') { throw 'Unexpected Cosmos package version/product.' }
    $backupDir = Join-Path $Repository ('artifacts\cosmos-updater\recovery-backup\' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    foreach ($relative in @('tools/InvokeCosmosUpdateAndRun.ps1', 'tools/TestSmpGsCompileConfiguration.ps1', 'tools/EnsureSmpGsPublicApi90.ps1')) {
        $member = $archive.GetEntry($relative)
        if ($null -eq $member) { throw "ZIP is missing $relative" }
        $target = Join-Path $Repository ($relative.Replace('/', '\'))
        if (Test-Path -LiteralPath $target -PathType Leaf) {
            $backup = Join-Path $backupDir ($relative.Replace('/', '\'))
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $backup) | Out-Null
            Copy-Item -LiteralPath $target -Destination $backup -Force
        }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
        [IO.Compression.ZipFileExtensions]::ExtractToFile($member,$target,$true)
        Write-Host ('[COSMOS] Repaired: ' + $relative) -ForegroundColor Green
    }
} finally { $archive.Dispose() }
Write-Host '[COSMOS] Launcher repaired. Applying the full update via UpdateAndRun.bat...' -ForegroundColor Green
$launcher = Join-Path $Repository 'UpdateAndRun.bat'
& cmd.exe /d /c ('"' + $launcher + '"')
if ($LASTEXITCODE -ne 0) { throw "UpdateAndRun.bat exited with code $LASTEXITCODE. Check build logs." }
Write-Host '[COSMOS] Repair and update completed successfully.' -ForegroundColor Green
