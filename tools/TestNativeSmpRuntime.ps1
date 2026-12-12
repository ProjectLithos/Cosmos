#Requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$clang = Get-Command clang -ErrorAction SilentlyContinue
if ($null -eq $clang) { throw 'Clang required for native SMP unit tests; refusing untested QEMU launch.' }
$source = Join-Path $root 'src\Cosmos.Kernel\Bootstrap\smp_runtime_blocks.c'
$test = Join-Path $root 'tests\NativeSmpRuntime\test.c'
if (-not (Test-Path $source) -or -not (Test-Path $test)) { throw 'Native SMP source or tests missing.' }
$output = Join-Path $root 'artifacts\smp-native-tests'
New-Item -Path $output -ItemType Directory -Force | Out-Null
$executable = Join-Path $output 'smp-runtime-test.exe'
& $clang.Source -std=c11 -Wall -Wextra -Werror -pedantic -DCOSMOS_RUNTIME_HOST_TEST $source $test -o $executable
if ($LASTEXITCODE -ne 0) { throw 'Native SMP test compilation failed.' }
foreach ($n in @(1, 2, 4, 8)) {
    $positions = if ($n -eq 1) { @(0) } else { @(0, [int]($n - 1)) }
    foreach ($bsp in $positions) {
        & $executable "$n" "$bsp"
        if ($LASTEXITCODE -ne 0) { throw "Native SMP test failed (CPUs=$n, BSP=$bsp)." }
        if ($n -gt 1) {
            & $executable "$n" "$bsp" 'foreign'
            if ($LASTEXITCODE -ne 0) { throw "Foreign GS preservation test failed (CPUs=$n, BSP=$bsp)." }
        }
    }
}
Write-Host '[COSMOS] PASS: native SMP topology tests (1/2/4/8 CPUs, varied BSP indices).' -ForegroundColor Green
