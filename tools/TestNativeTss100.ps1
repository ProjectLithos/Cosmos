#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$clang=Get-Command clang -ErrorAction Stop
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('CosmosTss100-'+[guid]::NewGuid().ToString('N')+'.exe')
try {
  & $clang.Source -std=c11 -Wall -Wextra -Werror -pedantic -DCOSMOS_TSS100_HOST_TEST (Join-Path $root 'src\Cosmos.Kernel\Bootstrap\smp_tss100.c') (Join-Path $root 'tests\NativeSmpRuntime\test_tss100.c') -o $tmp
  if($LASTEXITCODE -ne 0){throw 'Native TSS test compile failed.'}
  & $tmp
  if($LASTEXITCODE -ne 0){throw 'Native TSS test failed.'}
} finally {Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}
