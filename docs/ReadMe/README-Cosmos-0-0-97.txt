Cosmos OS 0.0.97 -- provisional AP-local native IDT milestone

Install: place Cosmos-0-0-97.zip in Downloads, run UpdateAndRun.bat.
The kernel project's own MSBuild prebuild step patches smp.c before its
multiarch package is produced. The patch is exact-match and idempotent.
A backup is saved only on the first successful patch. The source file is
NOT shipped wholesale in the ZIP: local source modifications are preserved.

Native AP startup now invokes the *existing* safe test-IDT installer before
recording the startup interrupt-state snapshot. It installs a distinct
256-entry IDT for each AP, keeps IF disabled, and uses the existing fatal
handler for unsupported vectors. The existing F2 software interrupt test
remains available. BSP interrupt state is untouched.

IMPORTANT: The IDT has no TSS/IST stack-switching provision, no general
exception dispatcher or full AP interrupt-safety validation. IDTR PRESENT
is a hardware register snapshot, not proof of production-grade interrupt
handling. No managed AP entry or scheduler/GC changes.

On QEMU, run smpgs, smpirq, smpprereq, then smpsoftirq as a separate opt-in
test. Report IDTR values and PASS/FAIL. Tests use all discovered APs.

Only increment the priority tracker after actual QEMU verification.
