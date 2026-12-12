Cosmos OS v0.0.102 - Cross-processor TSS/IST isolation gate

Install: copy Cosmos-0-0-102.zip to Downloads and run UpdateAndRun.bat.
In QEMU: smpgs; smpidt; smpist; smpistverify; smpsoftirq.

The new smpistverify is a read-only audit: it checks CPU/APIC identity,
native online status, GS binding, installed TSS and TR selector, distinct
GDT bases, an IDT with the 256-gate x86-64 limit (4095), IF disabled at
startup, and 16KiB disjoint IST ranges across all detected APs.

It does NOT exercise an exception, verify the live IST gate bit, set up a
managed secondary-CPU thread, or change GC/scheduler behavior. A PASS only
establishes that the published native snapshots are structurally consistent.

The build-time shell integration is idempotent across x64 and ARM64 builds.
