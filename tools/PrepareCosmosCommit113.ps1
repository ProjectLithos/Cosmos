#Requires -Version 5.1
<#
Prepare a Cosmos commit without modifying Git history or pushing anything.
Invoked by UpdateAndRun.bat commit before CommitCosmos-GitHub.ps1.
The existing commit script remains responsible for remote/branch checks,
staging, the final whitespace check, commit and safe push.
#>
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repositoryRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))

function Get-GitLines([string[]]$Arguments) {
    $result = @(& git -C $repositoryRoot @Arguments)
    if ($LASTEXITCODE -ne 0) {
        throw "Git failed: git $($Arguments -join ' ') (exit $LASTEXITCODE)"
    }
    return $result
}

try {
    $inside = @(Get-GitLines @('rev-parse', '--is-inside-work-tree'))
    if ($inside.Count -eq 0 -or $inside[0] -ne 'true') {
        throw 'Cosmos source directory is not a Git working tree.'
    }
    $top = @(Get-GitLines @('rev-parse', '--show-toplevel'))
    if ([IO.Path]::GetFullPath(($top[0] -replace '/', '\')).TrimEnd('\') -ine $repositoryRoot.TrimEnd('\')) {
        throw 'Refusing to prepare a commit outside the Cosmos repository.'
    }

    # Worktree-only backups from the versioned patch scripts must never enter
    # source control. If a backup was previously staged as a NEW file, unstage
    # only that file; never delete the developer's copy on disk.
    $newlyStaged = @(Get-GitLines @('diff', '--cached', '--name-only', '--diff-filter=A'))
    $unstagedCount = 0
    foreach ($relative in $newlyStaged) {
        if ($relative -match '(?i)(?:^|/)[^/]+(?:\.pre-[^/]+)?\.bak(?:\.[^/]*)?$') {
            & git -C $repositoryRoot restore --staged -- $relative
            if ($LASTEXITCODE -ne 0) {
                throw "Could not unstage generated backup: $relative"
            }
            $unstagedCount++
        }
    }

    # Only .bat and .cmd launchers are normalized automatically. Do not
    # rewrite arbitrary scripts or source, where whitespace may be meaningful.
    # Git's index may contain old staged versions; CommitCosmos-GitHub.ps1
    # re-stages the corrected worktree before checking and committing.
    $batchFiles = @(Get-GitLines @('ls-files', '--cached', '--others', '--exclude-standard', '--', '*.bat', '*.cmd'))
    $fixedCount = 0
    foreach ($relative in ($batchFiles | Sort-Object -Unique)) {
        if ([string]::IsNullOrWhiteSpace($relative)) { continue }
        $path = Join-Path $repositoryRoot ($relative.Replace('/', '\'))
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        $bytes = [IO.File]::ReadAllBytes($path)
        $bom = ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191)
        $offset = 0
        if ($bom) { $offset = 3 }
        # Strict UTF-8; fail rather than corrupt a legacy encoded batch file.
        $encoding = New-Object Text.UTF8Encoding($false, $true)
        $original = $encoding.GetString($bytes, $offset, $bytes.Length - $offset)
        $clean = [regex]::Replace($original, '(?m)[ \t]+(?=\r?$)', '')
        $clean = $clean.Replace("`r`n", "`n").Replace("`r", "`n").Replace("`n", "`r`n")
        if ($clean -cne $original) {
            [IO.File]::WriteAllText($path, $clean, (New-Object Text.UTF8Encoding($bom)))
            Write-Host "[COSMOS] Normalized batch whitespace: $relative" -ForegroundColor Green
            $fixedCount++
        }
    }
    Write-Host "[COSMOS] Commit preparation: $fixedCount batch files normalized, $unstagedCount generated backups unstaged." -ForegroundColor Cyan
    Write-Host '[COSMOS] Final Git checks, commit and push remain with CommitCosmos-GitHub.ps1.' -ForegroundColor Cyan
    exit 0
}
catch {
    Write-Host ('[COSMOS] Commit preparation failed: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host '[COSMOS] No commit, push, or Git history modification was performed by this preparation step.' -ForegroundColor Yellow
    exit 1
}
