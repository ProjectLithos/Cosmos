#Requires -Version 5.1
# Fail fast on the .NET source-generator requirement that caused 0.0.88 to fail.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$project = Join-Path $root 'src\Cosmos.Kernel.System\Cosmos.Kernel.System.csproj'
$diagnostic = Join-Path $root 'src\Cosmos.Kernel.System\Diagnostics\SmpGsDiagnostics.cs'
if (-not (Test-Path -LiteralPath $project -PathType Leaf)) {
    throw "Missing project: $project"
}
if (-not (Test-Path -LiteralPath $diagnostic -PathType Leaf)) {
    throw "Missing GS diagnostics source: $diagnostic"
}
[xml]$xml = [IO.File]::ReadAllText($project)
# Use an explicit boolean; never call .Count on XML or pipeline scalar output.
$enabled = $false
foreach ($group in @($xml.Project.PropertyGroup)) {
    if ($null -ne $group.AllowUnsafeBlocks -and
        [string]$group.AllowUnsafeBlocks -ieq 'true') {
        $enabled = $true
        break
    }
}
if ($enabled -ne $true) {
    throw 'Cosmos.Kernel.System requires AllowUnsafeBlocks=true for LibraryImport. Refusing lengthy build.'
}
$source = [IO.File]::ReadAllText($diagnostic)
if (-not $source.Contains('[LibraryImport(')) {
    throw 'SMP GS diagnostic source changed; verify the interop implementation before compiling.'
}
# Do not hide missing symbols by disabling RS0016. Require the tracked API to
# contain both declarations before invoking the expensive package build.
$api = Join-Path $root 'src\Cosmos.Kernel.System\PublicAPI.Unshipped.txt'
if (-not (Test-Path -LiteralPath $api -PathType Leaf)) { throw "Missing tracked API file: $api" }
$apiText = [IO.File]::ReadAllText($api)
foreach ($symbol in @(
    'Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics',
    'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.Status(uint logicalCpu) -> uint'
)) {
    if (-not (($apiText -split '\r?\n') -ccontains $symbol)) {
        throw "SMP GS public API declaration missing: $symbol"
    }
}
Write-Host '[SMP] LibraryImport /unsafe and PublicAPI preflight PASS.' -ForegroundColor Green
