#Requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$path = Join-Path $root 'src\Cosmos.Kernel\Bootstrap\smp.c'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Native SMP source missing: $path" }
$source = [IO.File]::ReadAllText($path)
$declaration = 'extern uint32_t __cosmos_runtime_install_ap_gs(uint32_t limine_index);'
$call = '        (void)__cosmos_runtime_install_ap_gs(index);'
if ($source.Contains($declaration) -and $source.Contains($call)) {
    Write-Host '[SMP] Native AP GS binding already installed.'
    exit 0
}
if ($source.Contains($declaration) -xor $source.Contains($call)) {
    throw 'Partial native AP GS integration; refusing to edit unfamiliar source.'
}
$header = '#include <stdint.h>'
$loopAnchor = '    uint64_t observed_epoch = 0;'
$entryAnchor = 'static void cosmos_smp_ap_entry(struct limine_smp_cpu *cpu)'
if ($source.Split([string[]]@($header), [StringSplitOptions]::None).Length -ne 2 -or
    $source.Split([string[]]@($loopAnchor), [StringSplitOptions]::None).Length -ne 2 -or
    -not $source.Contains($entryAnchor) -or
    $source.IndexOf($loopAnchor, [StringComparison]::Ordinal) -le
        $source.IndexOf($entryAnchor, [StringComparison]::Ordinal)) {
    throw 'SMP source layout differs from the reviewed branch; refusing unsafe patch.'
}
$eol = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$source = $source.Replace($header, $header + $eol + $declaration)
# The AP loop retries a native-only GS bind until BSP publishes the table.
# A disabled/foreign GS register remains untouched and AP work continues.
$source = $source.Replace($loopAnchor, $loopAnchor + $eol + $call)
$tmp = $path + '.smp87.tmp'
[IO.File]::WriteAllText($tmp, $source, [Text.UTF8Encoding]::new($false))
Move-Item -LiteralPath $tmp -Destination $path -Force
Write-Host '[SMP] Installed native-only AP GS binding at the existing AP loop.' -ForegroundColor Green
