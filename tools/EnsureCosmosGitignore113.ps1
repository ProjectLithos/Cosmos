#Requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$path = Join-Path $root '.gitignore'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
    throw 'Cosmos .gitignore does not exist: refusing to overwrite repo ignore rules.'
}
$text = [IO.File]::ReadAllText($path)
$marker = '# Cosmos generated patcher backups (commit hygiene 0.0.113)'
if ($text.Contains($marker)) { exit 0 }
$extra = "`n$marker`n*.bak`n*.bak.*`n"
[IO.File]::AppendAllText($path, $extra, (New-Object Text.UTF8Encoding($false)))
Write-Host '[COSMOS] Added generated backup exclusions to .gitignore.'
