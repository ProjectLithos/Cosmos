Cosmos 0.0.95 - Native AP prerequisite audit

Run UpdateAndRun.bat normally. The update adds an additive DevKernel MSBuild target,
which runs the idempotent ApplySmpPrerequisites95.ps1 script before the C# compile.
Existing SmpCommands.cs modifications are preserved: the script inserts only the
new smpprereq command and method and refuses partially applied changes.

In QEMU, run:
    smpgs
    smpirq
    smpprereq

The last command reports native AP GS, APIC, IDTR snapshot and boot interrupt-flag
state per detected AP. Passing means only native snapshot prerequisites passed.
It does not mean an AP-local IDT/TSS is installed, interrupt delivery is safe,
or that managed AP scheduling/GC can run. No managed AP entry is enabled.

No GitHub commit until actual QEMU behavior and test logs are confirmed.
