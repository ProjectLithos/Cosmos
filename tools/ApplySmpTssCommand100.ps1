#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) { $Repository=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
$path=Join-Path $Repository 'examples\DevKernel\Commands\SmpCommands.cs'
$source=[IO.File]::ReadAllText($path)
if($source.Contains('private static void AuditInstalledTss100()') -and $source.Contains('Name = "smpist"')) { Write-Host '[SMP] smpist already installed.';exit 0 }
if($source.Contains('private static void AuditInstalledTss100()') -or $source.Contains('Name = "smpist"')) { throw 'Partial smpist integration; refusing patch.' }
$nl=if($source.Contains("`r`n")){"`r`n"}else{"`n"}
$reg=@'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smpist",
            Usage = "smpist",
            Description = "Verify AP-local TSS, GDT selector and four dedicated exception stacks",
            Execute = static (context, args) => AuditInstalledTss100(),
        });
'@
$method=@'
    /// <summary>Read-only native AP TSS/IST hardware installation audit.</summary>
    private static void AuditInstalledTss100()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        if (count == 0u || count > 64u || bsp >= count)
        {
            Write("[SMP IST] FAIL invalid processor topology.");
            return;
        }
        uint passed = 0u;
        uint checkedCpus = 0u;
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            if (cpu == bsp)
            {
                continue;
            }
            checkedCpus++;
            uint status = SmpGsDiagnostics.TssStatus(cpu);
            uint selector = SmpGsDiagnostics.TssSelector(cpu);
            ulong gdt = SmpGsDiagnostics.TssGdtBase(cpu);
            bool ok = status == 1u && selector >= 8u && (selector & 7u) == 0u
                && gdt != 0u && SmpHardwareDiagnostics.HasStarted(cpu);
            for (uint slot = 0u; slot < 4u; slot++)
            {
                ulong top = SmpGsDiagnostics.IstStackTop(cpu, slot);
                if (top == 0u || (top & 15u) != 0u)
                {
                    ok = false;
                }
                for (uint previous = 0u; previous < cpu; previous++)
                {
                    if (previous != bsp && top == SmpGsDiagnostics.IstStackTop(previous, slot))
                    {
                        ok = false;
                    }
                }
            }
            if (ok)
            {
                passed++;
            }
            Write("[SMP IST] " + (ok ? "PASS" : "FAIL") + " CPU=" + cpu
                + " TSS status=" + status + " TR=0x" + selector.ToString("X4")
                + " GDT=0x" + gdt.ToString("X16")
                + " IST1=0x" + SmpGsDiagnostics.IstStackTop(cpu, 0u).ToString("X16")
                + " IST2=0x" + SmpGsDiagnostics.IstStackTop(cpu, 1u).ToString("X16")
                + " IST3=0x" + SmpGsDiagnostics.IstStackTop(cpu, 2u).ToString("X16")
                + " IST4=0x" + SmpGsDiagnostics.IstStackTop(cpu, 3u).ToString("X16"));
        }
        if (checkedCpus == 0u)
        {
            Write("[SMP IST] SKIP: single CPU, no AP TSS to verify.");
            return;
        }
        bool all = passed == checkedCpus && SmpHardwareDiagnostics.OnlineCount == count;
        Write("[SMP IST] " + (all ? "PASS" : "FAIL") + " TSS/IST installed=" + passed + "/" + checkedCpus);
        Write("[SMP IST] IST hardware snapshots do not prove exception dispatch or managed GC safety.");
    }

'@
$register='        shell.Register("SMP", new ShellCommand'
$anchor='    private static void Write(string value)'
if(-not $source.Contains($register) -or -not $source.Contains($anchor)) { throw 'Unexpected DevKernel shell; patch refused.' }
$source=$source.Replace($register,$reg.Replace("`n",$nl)+$nl+$register)
$source=$source.Replace($anchor,$method.Replace("`n",$nl)+$anchor)
[IO.File]::WriteAllText($path,$source,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Registered smpist TSS/IST verification command.'
