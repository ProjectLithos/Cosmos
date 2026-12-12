#Requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Caller)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
Write-Host ('[COSMOS] Calling BAT: ' + $Caller) -ForegroundColor Cyan
$installedPath = Join-Path $root 'artifacts\cosmos-updater\last-extracted-version.txt'
$installed = if (Test-Path -LiteralPath $installedPath -PathType Leaf) {
    ([IO.File]::ReadAllText($installedPath)).Trim()
} else { '(none)' }
Write-Host ('[COSMOS] Installed ZIP version: ' + $installed)
$packages = @(
    foreach ($folder in @((Join-Path $env:USERPROFILE 'Documents\Downloads'),
                           (Join-Path $env:USERPROFILE 'Downloads'))) {
        if (-not (Test-Path -LiteralPath $folder -PathType Container)) { continue }
        foreach ($file in (Get-ChildItem -LiteralPath $folder -Filter 'Cosmos-*-*-*.zip' -File)) {
            if ($file.Name -match '^Cosmos-(\d+)-(\d+)-(\d+)\.zip$') {
                [pscustomobject]@{ Name=$file.Name; Path=$file.FullName;
                    Version=[version]::new([int]$Matches[1],[int]$Matches[2],[int]$Matches[3]);
                    NewSeries=([int]$Matches[1] -eq 0 -and [int]$Matches[2] -eq 0) }
            }
        }
    }
)
$new = @($packages | Where-Object { $_.NewSeries })
$candidates = if ($new.Length -gt 0) { $new } else { $packages }
$latest = $candidates | Sort-Object Version -Descending | Select-Object -First 1
if ($null -ne $latest) {
    Write-Host ('[COSMOS] Selected ZIP: ' + $latest.Name + ' (version ' + $latest.Version.ToString(3) + ')') -ForegroundColor Cyan
    Write-Host ('[COSMOS] ZIP location: ' + $latest.Path)
} else {
    Write-Host '[COSMOS] Selected ZIP: none; building installed source.' -ForegroundColor Yellow
}
