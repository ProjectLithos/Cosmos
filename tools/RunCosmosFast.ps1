#Requires -Version 5.1
<#
.SYNOPSIS
  Conservative fast DevKernel rebuild: reuse unchanged Cosmos packages.
.DESCRIPTION
  Full UpdateAndRun.bat remains the canonical updater and builder. This
  optional fast lane is available only after a clean full build and tests.
  It refuses to reuse packages if any package-input source differs, if a
  required staged/package output is missing, or if a newer update is waiting.
  It never commits and it never substitutes for hardware SMP validation.
#>
[CmdletBinding()]
param([switch]$RecordBaseline)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$stateDir = Join-Path $root 'artifacts\cosmos-updater'
$stamp = Join-Path $stateDir 'fast-build-baseline.json'
$packageDir = Join-Path $root 'artifacts\package\release'
$stageDir = Join-Path $root 'artifacts\multiarch'
$logDir = Join-Path $root 'Logs'

function Get-InputsDigest {
    # Intentionally include the complete in-tree package inputs, not just git
    # HEAD: locally installed ZIPs and uncommitted edits must invalidate cache.
    $paths = New-Object 'System.Collections.Generic.List[string]'
    foreach ($dir in @('src', 'tests')) {
        $base = Join-Path $root $dir
        if (Test-Path -LiteralPath $base -PathType Container) {
            foreach ($file in (Get-ChildItem -LiteralPath $base -File -Recurse -ErrorAction Stop)) {
                if ($file.FullName -match '[\\/](bin|obj|\.vs)[\\/]') { continue }
                if ($file.Name -match '\.(cs|csproj|props|targets|c|h|s|S|asm|json|xml|resx|txt|nuspec)$') {
                    $paths.Add($file.FullName)
                }
            }
        }
    }
    foreach ($file in (Get-ChildItem -LiteralPath $root -File -ErrorAction Stop)) {
        if ($file.Name -match '(\.props|\.targets|\.json|\.config|\.slnx|\.bat)$') { $paths.Add($file.FullName) }
    }
    foreach ($name in @('BuildCosmos-Windows.ps1', 'TestNativeSmpRuntime.ps1',
                        'InvokeCosmosUpdateAndRun.ps1', 'RunCosmosFast.ps1')) {
        $file = Join-Path $root ('tools\' + $name)
        if (Test-Path -LiteralPath $file -PathType Leaf) { $paths.Add($file) }
    }
    $hash = [System.Security.Cryptography.SHA256]::Create()
    $utf8 = [System.Text.UTF8Encoding]::new($false)
    try {
        foreach ($name in ($paths | Sort-Object -Unique)) {
            $relative = $name.Substring($root.Length).Replace('\', '/').ToLowerInvariant()
            $header = $utf8.GetBytes($relative + [char]0)
            [void]$hash.TransformBlock($header, 0, $header.Length, $header, 0)
            $stream = [IO.File]::OpenRead($name)
            try {
                $buffer = New-Object byte[] 65536
                while (($count = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
                    [void]$hash.TransformBlock($buffer, 0, $count, $buffer, 0)
                }
            } finally { $stream.Dispose() }
        }
        # The runtime/toolchain submodules contribute build inputs. If any
        # submodule is dirty, we deliberately disable the cache rather than
        # guess which generated binaries are affected.
        foreach ($sub in @('dotnet/runtime', 'src/Cosmos.Kernel.Native.MultiArch/ACPI/uacpi')) {
            $location = Join-Path $root ($sub.Replace('/', '\'))
            if (-not (Test-Path -LiteralPath $location -PathType Container)) { throw "Missing build dependency: $sub" }
            $revision = (& git -C $location rev-parse HEAD 2>$null)
            if ($LASTEXITCODE -ne 0 -or -not $revision) { throw "Cannot identify dependency revision: $sub" }
            $dirty = @(& git -C $location status --porcelain --untracked-files=no 2>$null)
            if ($LASTEXITCODE -ne 0 -or $dirty.Count -ne 0) { throw "Dependency is modified: $sub. Full build required." }
            $bytes = $utf8.GetBytes($sub + '=' + ($revision -join '').Trim() + "`n")
            [void]$hash.TransformBlock($bytes, 0, $bytes.Length, $bytes, 0)
        }
        [void]$hash.TransformFinalBlock((New-Object byte[] 0), 0, 0)
        return [BitConverter]::ToString($hash.Hash).Replace('-', '').ToLowerInvariant()
    } finally { $hash.Dispose() }
}
function Get-SdkVersion {
    $config = Get-Content -LiteralPath (Join-Path $root 'global.json') -Raw | ConvertFrom-Json
    return [string]$config.'msbuild-sdks'.'Cosmos.Sdk'
}
function Assert-PackageInputs {
    $version = Get-SdkVersion
    $base = @('Cosmos.Sdk', 'Cosmos.Kernel', 'Cosmos.Kernel.Core', 'Cosmos.Kernel.HAL',
              'Cosmos.Kernel.Plugs', 'Cosmos.Kernel.System', 'Cosmos.Kernel.Contracts',
              'Cosmos.Kernel.Native.X64', 'Cosmos.Kernel.Native.ARM64',
              'Cosmos.Kernel.Native.MultiArch', 'Cosmos.Build.Ilc',
              'Cosmos.Build.Patcher', 'Cosmos.BCL')
    foreach ($id in $base) {
        $path = Join-Path $packageDir "$id.$version.nupkg"
        if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or
            (Get-Item -LiteralPath $path).Length -eq 0) { throw "Missing package: $path" }
    }
    foreach ($id in @('Cosmos.Kernel','Cosmos.Kernel.Core','Cosmos.Kernel.HAL',
                       'Cosmos.Kernel.System','Cosmos.Kernel.Plugs')) {
        foreach ($arch in @('x64', 'arm64')) {
            $file = Join-Path $stageDir "$id\$arch\$id.dll"
            if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing staging output: $file" }
        }
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    foreach ($id in @('Cosmos.Kernel','Cosmos.Kernel.Core','Cosmos.Kernel.HAL',
                       'Cosmos.Kernel.System','Cosmos.Kernel.Plugs')) {
        $path = Join-Path $packageDir "$id.$version.nupkg"
        $archive = [IO.Compression.ZipFile]::OpenRead($path)
        try {
            foreach ($rid in @('linux-x64', 'linux-arm64')) {
                if ($null -eq $archive.GetEntry("runtimes/$rid/lib/net10.0/$id.dll")) {
                    throw "Incomplete package: $path ($rid)"
                }
            }
        } finally { $archive.Dispose() }
    }
}
function Get-InstalledVersion {
    $file = Join-Path $stateDir 'last-extracted-version.txt'
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw 'No installed Cosmos update record.' }
    return (Get-Content -LiteralPath $file -Raw).Trim()
}
function Assert-NoPendingUpdate([string]$Installed) {
    foreach ($folder in @((Join-Path $env:USERPROFILE 'Documents\Downloads'),
                          (Join-Path $env:USERPROFILE 'Downloads'))) {
        if (-not (Test-Path -LiteralPath $folder -PathType Container)) { continue }
        foreach ($file in (Get-ChildItem -LiteralPath $folder -Filter 'Cosmos-*-*-*.zip' -File)) {
            if ($file.Name -match '^Cosmos-(\d+)-(\d+)-(\d+)\.zip$' -and
                [int]$Matches[1] -eq 0 -and [int]$Matches[2] -eq 0 -and
                [version]::new(0,0,[int]$Matches[3]) -gt [version]$Installed) {
                throw "A newer update ($($file.Name)) is waiting. Use UpdateAndRun.bat first."
            }
        }
    }
}
function Write-Baseline {
    Assert-PackageInputs
    $version = Get-InstalledVersion
    $digest = Get-InputsDigest
    New-Item -Path $stateDir -ItemType Directory -Force | Out-Null
    [pscustomobject]@{ InstalledVersion=$version; SdkVersion=(Get-SdkVersion);
                       InputsDigest=$digest } |
        ConvertTo-Json | Set-Content -LiteralPath $stamp -Encoding UTF8
    Write-Host "[FAST] Saved trusted package-input fingerprint for Cosmos $version." -ForegroundColor DarkGreen
}
function Run-FullFallback([string]$Reason) {
    Write-Host "[FAST] Full build required: $Reason" -ForegroundColor Yellow
    & (Join-Path $root 'UpdateAndRun.bat')
    if ($LASTEXITCODE -ne 0) { throw "Full build failed (exit code $LASTEXITCODE)." }
}

try {
    Push-Location $root
    try {
        if ($RecordBaseline) { Write-Baseline; exit 0 }
        if (-not (Test-Path -LiteralPath $stamp -PathType Leaf)) {
            Run-FullFallback 'No trusted baseline recorded yet.'
            exit 0
        }
        $baseline = Get-Content -LiteralPath $stamp -Raw | ConvertFrom-Json
        $installed = Get-InstalledVersion
        try { Assert-NoPendingUpdate $installed }
        catch { Run-FullFallback $_.Exception.Message; exit 0 }
        if ($baseline.InstalledVersion -ne $installed -or
            $baseline.SdkVersion -ne (Get-SdkVersion)) {
            Run-FullFallback 'Installed update or SDK version changed.'
            exit 0
        }
        $current = Get-InputsDigest
        if ($current -ne [string]$baseline.InputsDigest) {
            Run-FullFallback 'Package inputs changed.'
            exit 0
        }
        try { Assert-PackageInputs }
        catch { Run-FullFallback $_.Exception.Message; exit 0 }

        # No source package has changed. DevKernel-only changes need only
        # republish the ISO; the full architecture builds are not repeated.
        New-Item -Path $logDir -ItemType Directory -Force | Out-Null
        $fastLog = Join-Path $logDir 'BuildFastOutput.txt'
        Write-Host '[FAST] Cosmos source packages unchanged. Publishing DevKernel only.' -ForegroundColor Cyan
        $publishStart = Get-Date
        & dotnet publish examples/DevKernel/DevKernel.csproj -c Debug -r linux-x64 `
            -p:CosmosArch=x64 -p:Platform=AnyCPU -p:PlatformTarget=AnyCPU `
            -o output-x64 2>&1 | Tee-Object -FilePath $fastLog
        $exitCode = $LASTEXITCODE
        if ($exitCode -ne 0) { throw "Fast DevKernel publish failed (exit $exitCode)." }
        if (Select-String -LiteralPath $fastLog -Pattern '(?i)(^|\s)(warning|error)\s+[A-Z]+\d+\s*:' -Quiet) {
            throw 'Fast build emitted compiler warnings/errors. QEMU launch refused.'
        }
        $iso = Join-Path $root 'output-x64\DevKernel.iso'
        if (-not (Test-Path -LiteralPath $iso -PathType Leaf)) { throw "ISO not created: $iso" }
        # Keep all mandatory tests, even when we reuse the base packages.
        foreach ($project in @(
            'tests\Cosmos.Kernel.Contracts.ArchitectureTests\Cosmos.Kernel.Contracts.ArchitectureTests.csproj',
            'tests\Cosmos.Kernel.Contracts.IpcTests\Cosmos.Kernel.Contracts.IpcTests.csproj',
            'tests\Cosmos.Kernel.Contracts.MemoryTests\Cosmos.Kernel.Contracts.MemoryTests.csproj',
            'tests\Cosmos.Kernel.Contracts.PagingTests\Cosmos.Kernel.Contracts.PagingTests.csproj',
            'tests\Cosmos.Kernel.Contracts.TransportTests\Cosmos.Kernel.Contracts.TransportTests.csproj'
        )) {
            & dotnet run --project $project --configuration Release
            if ($LASTEXITCODE -ne 0) { throw "Mandatory test failed: $project" }
        }
        & powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'tools\TestNativeSmpRuntime.ps1')
        if ($LASTEXITCODE -ne 0) { throw 'Native SMP tests failed.' }
        Write-Host '[FAST] Publish and tests passed. Launching QEMU.' -ForegroundColor Green
        & powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'tools\RunCosmos-Qemu.ps1')
        if ($LASTEXITCODE -ne 0) { throw "QEMU launcher failed (exit $LASTEXITCODE)." }
    } finally { Pop-Location }
} catch {
    Write-Host ('[FAST] ERROR: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
