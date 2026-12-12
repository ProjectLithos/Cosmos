#Requires -Version 5.1
<#
Cosmos update/build/audit/launch controller.
UpdateAndRun.bat is deliberately a SINGLE LINE: an installer may replace that
batch file during UpdateAndBuild.bat, so it must never resume reading more
batch instructions at a stale offset after extraction.
#>
[CmdletBinding()]
param(
    [string]$Mode = '',
    [string]$ExtraArgument = ''
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = $null

function Invoke-Child([string]$Script, [string[]]$Arguments) {
    if (-not (Test-Path -LiteralPath $Script -PathType Leaf)) {
        Write-Host "ERROR: Required script missing: $Script" -ForegroundColor Red
        return 2
    }
    & powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $Script @Arguments | Out-Host
    $childExitCode = [int]$LASTEXITCODE
    return $childExitCode
}

function Repair-ManagedSmpGcCommitWhitespace([string]$RepositoryRoot) {
    # Only repair the two previously delivered SMP/GC source patch scripts.
    # The actual scripts may contain local work not yet pushed to GitHub;
    # therefore DO NOT replace them with a package copy or a generic template.
    foreach ($relative in @('tools/ApplyManagedSmpGc76.ps1', 'tools/ApplyManagedSmpGc77.ps1')) {
        $path = Join-Path $RepositoryRoot ($relative.Replace('/', '\'))
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            Write-Host "[COSMOS] Whitespace check: not present; skipping $relative"
            continue
        }

        # Preserve UTF-8 BOM and existing LF/CRLF line endings. Changing the
        # content only if needed avoids unintended worktree modifications.
        $bytes = [System.IO.File]::ReadAllBytes($path)
        $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 239 -and
            $bytes[1] -eq 187 -and $bytes[2] -eq 191
        $utf8 = New-Object System.Text.UTF8Encoding($false, $true)
        $text = $utf8.GetString($bytes, $(if ($hasBom) { 3 } else { 0 }),
            $bytes.Length - $(if ($hasBom) { 3 } else { 0 }))
        $clean = [regex]::Replace($text, '(?m)[ \t]+(?=\r?$)', '')
        if ($clean -cne $text) {
            $writerEncoding = New-Object System.Text.UTF8Encoding($hasBom)
            [System.IO.File]::WriteAllText($path, $clean, $writerEncoding)
            Write-Host "[COSMOS] Removed trailing whitespace: $relative" -ForegroundColor Green
        } else {
            Write-Host "[COSMOS] Whitespace already clean: $relative"
        }
    }
}

try {
    $root = [IO.Path]::GetFullPath((Join-Path -Path $PSScriptRoot -ChildPath '..'))
    if (-not (Test-Path -LiteralPath $root -PathType Container)) {
        throw "Repository root does not exist: $root"
    }
    Write-Host '[COSMOS] Entry point: UpdateAndRun.bat (launcher 0.0.94)' -ForegroundColor Cyan
    $display = Join-Path $root 'tools\ShowCosmosInvocation.ps1'
    if (Test-Path -LiteralPath $display -PathType Leaf) {
        & $display -Caller 'UpdateAndRun.bat'
    }
    if (-not [string]::IsNullOrEmpty($ExtraArgument)) {
        throw 'Usage: UpdateAndRun.bat [run|commit]'
    }
    if ($Mode -ieq 'run') {
        exit (Invoke-Child (Join-Path $root 'tools\RunCosmos-Qemu.ps1') @())
    }
    if ($Mode -ieq 'commit') {
        Repair-ManagedSmpGcCommitWhitespace $root
        $ignoreExit = Invoke-Child (Join-Path $root 'tools\EnsureCosmosGitignore113.ps1') @()
        if ($ignoreExit -ne 0) { throw 'Git ignore preparation failed; no commit/push attempted.' }
        $prepareExit = Invoke-Child (Join-Path $root 'tools\PrepareCosmosCommit113.ps1') @()
        if ($prepareExit -ne 0) { throw 'Git commit preparation failed; no commit/push attempted.' }
        exit (Invoke-Child (Join-Path $root 'tools\CommitCosmos-GitHub.ps1') @())
    }
    if (-not [string]::IsNullOrEmpty($Mode)) {
        throw 'Usage: UpdateAndRun.bat [run|commit]'
    }

    $builder = Join-Path $root 'UpdateAndBuild.bat'
    $audit = Join-Path $root 'tools\CheckCosmosDiagnostics.ps1'
    if (-not (Test-Path -LiteralPath $builder -PathType Leaf)) {
        throw "Missing builder: $builder"
    }
    if (-not (Test-Path -LiteralPath $audit -PathType Leaf)) {
        throw "Missing diagnostics auditor: $audit"
    }

    # IMPORTANT: UpdateAndBuild.bat installs a pending ZIP before compiling.
    # Running versioned preflights before it would invoke old scripts, prevent
    # installation of the fix and lock the updater in a self-repair deadlock.
    # Repair tracked GS API before C# compilation; do not suppress RS0016.
    $apiRepair = Join-Path $root 'tools\EnsureSmpGsPublicApi90.ps1'
    if (Test-Path -LiteralPath $apiRepair -PathType Leaf) {
        $apiExit = Invoke-Child $apiRepair @()
        if ($apiExit -ne 0) { throw 'GS public API repair failed; build not started.' }
    }
    # Fix the known DevKernel IDE0011 pair before the expensive build. The
    # one-time 0.0.93 repair launcher installs this helper before first run.
    $gsBraces = Join-Path $root 'tools\FixSmpGsBraces93.ps1'
    if (Test-Path -LiteralPath $gsBraces -PathType Leaf) {
        $fixExit = Invoke-Child $gsBraces @()
        if ($fixExit -ne 0) { throw 'GS command braces repair failed; build not started.' }
    }
    # Ensure the GS bind is retried inside the AP worker loop rather than
    # attempted only once before BSP publication.
    $gsRetry = Join-Path $root 'tools\ApplySmpGs94.ps1'
    if (Test-Path -LiteralPath $gsRetry -PathType Leaf) {
        $retryExit = Invoke-Child $gsRetry @()
        if ($retryExit -ne 0) { throw 'Native AP GS retry repair failed; build not started.' }
    }
    & $builder
    $buildExit = [int]$LASTEXITCODE

    if ($buildExit -eq 0) {
        $gsPreflight = Join-Path $root 'tools\TestSmpGsCompileConfiguration.ps1'
        $gsPreflightExit = Invoke-Child $gsPreflight @()
        if ($gsPreflightExit -ne 0) {
            throw 'GS diagnostic compile prerequisites failed after build; QEMU not launched.'
        }
    }

    Write-Host ''
    Write-Host '[COSMOS] Auditing current build logs for both architectures...'
    $auditReport = Join-Path $root 'Logs\BuildDiagnosticsAudit.txt'
    if (Test-Path -LiteralPath $auditReport -PathType Leaf) {
        Remove-Item -LiteralPath $auditReport -Force
    }
    $auditExit = Invoke-Child $audit @('-RequireBothArchitectures')
    if ($auditExit -eq 0 -and -not (Test-Path -LiteralPath $auditReport -PathType Leaf)) {
        Write-Host 'ERROR: Diagnostics returned success without writing a report.' -ForegroundColor Red
        $auditExit = 2
    }
    if ($auditExit -eq 0) {
        $auditText = [IO.File]::ReadAllText($auditReport)
        if (-not $auditText.Contains('COMPLETED WITHOUT CAPTURED DIAGNOSTICS')) {
            Write-Host 'ERROR: Diagnostics report does not certify a clean build.' -ForegroundColor Red
            $auditExit = 2
        }
    }

    if ($buildExit -ne 0) {
        Write-Host "ERROR: Build failed (exit code $buildExit). QEMU not launched." -ForegroundColor Red
        exit 1
    }
    if ($auditExit -ne 0) {
        Write-Host "ERROR: Diagnostics audit failed (exit code $auditExit). See Logs\BuildDiagnosticsAudit.txt." -ForegroundColor Red
        Write-Host 'QEMU not launched. A completed ISO is preserved.'
        exit 1
    }
    # Contract checks run on the Windows host after the main builds, and are a
    # mandatory gate before QEMU. The kernel itself does not yet implement
    # syscall transport or protected user processes; these checks cover the
    # architecture rules, IPC framing and transport, x64 paging-entry semantics, physical-frame ownership bookkeeping and user-address bounds only. None of these activates hardware isolation.
    foreach ($project in @(
        'tests\Cosmos.Kernel.Contracts.ArchitectureTests\Cosmos.Kernel.Contracts.ArchitectureTests.csproj',
        'tests\Cosmos.Kernel.Contracts.IpcTests\Cosmos.Kernel.Contracts.IpcTests.csproj',
        'tests\Cosmos.Kernel.Contracts.MemoryTests\Cosmos.Kernel.Contracts.MemoryTests.csproj',
        'tests\Cosmos.Kernel.Contracts.PagingTests\Cosmos.Kernel.Contracts.PagingTests.csproj',
        'tests\Cosmos.Kernel.Contracts.TransportTests\Cosmos.Kernel.Contracts.TransportTests.csproj'
    )) {
        $projectPath = Join-Path $root $project
        if (-not (Test-Path -LiteralPath $projectPath -PathType Leaf)) {
            throw "Required kernel contract test project missing: $project"
        }
        Write-Host "[COSMOS] Running mandatory contract tests: $project"
        & dotnet run --project $projectPath --configuration Release
        $testExit = [int]$LASTEXITCODE
        if ($testExit -ne 0) {
            Write-Host "ERROR: Kernel contract tests failed (exit code $testExit). QEMU not launched." -ForegroundColor Red
            exit 1
        }
    }
    # Portable native CPU topology checks must pass before QEMU. This tests
    # native metadata only; managed AP entry is intentionally still disabled.
    $smpNativeTest = Join-Path $root 'tools\TestNativeSmpRuntime.ps1'
    $smpTestExit = Invoke-Child $smpNativeTest @()
    if ($smpTestExit -ne 0) {
        Write-Host "ERROR: Native SMP runtime tests failed (exit code $smpTestExit). QEMU not launched." -ForegroundColor Red
        exit 1
    }
    # A trusted fast-build baseline is recorded only after a successful complete
    # build, diagnostics audit and mandatory host tests. The optimized path is
    # separate from UpdateAndRun and never replaces this verified full path.
    $fastBuilder = Join-Path $root 'tools\RunCosmosFast.ps1'
    if (Test-Path -LiteralPath $fastBuilder -PathType Leaf) {
        & powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $fastBuilder -RecordBaseline
        if ($LASTEXITCODE -ne 0) { Write-Host '[COSMOS] Fast cache unavailable; normal build and QEMU are unaffected.' -ForegroundColor Yellow }
    }
    Write-Host '[COSMOS] Build, diagnostics and contract tests succeeded. Launching QEMU...' -ForegroundColor Green
    exit (Invoke-Child (Join-Path $root 'tools\RunCosmos-Qemu.ps1') @())
}
catch {
    Write-Host ('ERROR: Cosmos launcher: ' + $_.Exception.Message) -ForegroundColor Red
    exit 2
}
