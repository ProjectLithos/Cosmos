Cosmos 0.0.96 - SMP prerequisite diagnostic repair

Install using UpdateAndRun.bat as usual. It adds a second idempotent precompile
patch, which runs after the v95 command installer and changes only the
AuditNativeCpuPrerequisites method, preserving other commands.

QEMU test: smpgs, smpirq, smpprereq

The v95 audit required a nonzero IDTR as a *native baseline* prerequisite,
which incorrectly merges native AP bring-up with a separate interrupt setup
milestone. The v96 report now has two separate status lines per AP:
- PASS/FAIL native AP GS, APIC, identity, snapshot and IF state.
- PRESENT/BLOCKED IDTR base and limit, with exact observed values.

IDTR PRESENT never claims the table is safe. IDTR BLOCKED is an outstanding
requirement, not a false PASS. No native interrupt enable, IDT mutation,
GC changes, managed AP entry, or scheduler activation in this update.

Next: build AP-local IDT/exception-stack/TSS provisioning after confirming
actual IDTR values with QEMU. No commit until runtime hardware checks pass.
