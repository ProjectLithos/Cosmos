@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "COSMOS_REPAIR_SELF=%~f0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "$f=[IO.File]::ReadAllText($env:COSMOS_REPAIR_SELF);$m=[regex]::Match($f,'(?m)^### COSMOS_REPAIR_SCRIPT ###\r?\n');if(-not $m.Success){throw 'Repair script marker missing.'};& ([scriptblock]::Create($f.Substring($m.Index+$m.Length)))"
exit /b %ERRORLEVEL%
### COSMOS_REPAIR_SCRIPT ###
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = 'C:\OSDev\Cosmos-Git'
$version = '0.0.93'
Write-Host '[COSMOS] Calling BAT: RepairCosmos-0-0-93.bat' -ForegroundColor Cyan
Write-Host ('[COSMOS] Recovery ZIP version: ' + $version) -ForegroundColor Cyan
try {
    if (-not (Test-Path -LiteralPath (Join-Path $root 'cosmos.slnx') -PathType Leaf)) { throw "Cannot locate Cosmos source: $root" }
    $repairDir = Split-Path -Parent $env:COSMOS_REPAIR_SELF
    $dirs = @($repairDir, (Join-Path $env:USERPROFILE 'Documents\Downloads'), (Join-Path $env:USERPROFILE 'Downloads')) | Select-Object -Unique
    $archivePath = $null
    foreach ($dir in $dirs) {
        $candidate = Join-Path $dir 'Cosmos-0-0-93.zip'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $archivePath = $candidate; break }
    }
    if ($null -eq $archivePath) { throw 'Cosmos-0-0-93.zip not found; put both files in Downloads.' }
    Write-Host ('[COSMOS] Selected ZIP: ' + [IO.Path]::GetFileName($archivePath)) -ForegroundColor Cyan
    Write-Host ('[COSMOS] ZIP location: ' + $archivePath)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($archivePath)
    try {
        $entry = $archive.GetEntry('cosmos-update.json')
        if ($null -eq $entry) { throw 'ZIP manifest missing.' }
        $reader = [IO.StreamReader]::new($entry.Open())
        try { $meta = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
        if ([string]$meta.version -ne $version -or [string]$meta.product -ne 'Cosmos Gen3 Multi-Kernel') {
            throw 'Wrong ZIP version or product.'
        }
        $backup = Join-Path $root ('artifacts\cosmos-updater\recovery-backup\' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
        foreach ($rel in @('tools/FixSmpGsBraces93.ps1','tools/ApplySmpGs88.ps1','tools/InvokeCosmosUpdateAndRun.ps1')) {
            $member = $archive.GetEntry($rel)
            if ($null -eq $member) { throw "Required ZIP member missing: $rel" }
            $target = Join-Path $root ($rel.Replace('/', '\'))
            if (Test-Path -LiteralPath $target -PathType Leaf) {
                $previous = Join-Path $backup ($rel.Replace('/', '\'))
                New-Item -ItemType Directory -Force -Path (Split-Path -Parent $previous) | Out-Null
                Copy-Item -LiteralPath $target -Destination $previous -Force
            }
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($member,$target,$true)
            Write-Host ('[COSMOS] Repaired: ' + $rel) -ForegroundColor Green
        }
    } finally { $archive.Dispose() }
    & powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'tools\FixSmpGsBraces93.ps1')
    if ($LASTEXITCODE -ne 0) { throw "SMP braces repair failed (exit $LASTEXITCODE)." }
    Write-Host '[COSMOS] Running UpdateAndRun.bat...' -ForegroundColor Cyan
    $auditPath = Join-Path $root 'Logs\BuildDiagnosticsAudit.txt'
    if (Test-Path -LiteralPath $auditPath -PathType Leaf) { Remove-Item -LiteralPath $auditPath -Force }
    & cmd.exe /d /c ('"' + (Join-Path $root 'UpdateAndRun.bat') + '"')
    $launchCode = [int]$LASTEXITCODE
    if ($launchCode -ne 0) { throw "UpdateAndRun.bat failed (exit $launchCode)." }
    # Some older batch wrappers incorrectly returned 0 even after build failures.
    if (-not (Test-Path -LiteralPath $auditPath -PathType Leaf)) {
        throw 'Build/diagnostic audit missing: cannot report success.'
    }
    $auditText = [IO.File]::ReadAllText($auditPath)
    if ($auditText -match '(?m)^Cosmos diagnostic audit: FAILED' -or
        $auditText -notmatch 'COMPLETED WITHOUT CAPTURED DIAGNOSTICS' -or
        $auditText -notmatch 'DevKernel ISO completion marker: True') {
        throw 'Build not certified successful: see Logs\BuildDiagnosticsAudit.txt (QEMU may not have launched).'
    }
    Write-Host '[COSMOS] Clean build, completed ISO and diagnostics confirmed.' -ForegroundColor Green
    exit 0
} catch {
    Write-Host ('[COSMOS] REPAIR/BUILD FAILED: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
