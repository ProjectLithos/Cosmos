Cosmos OS 0.0.99 — AP GDT / task register / native stack inspection

0.0.98 smpidt verified in QEMU by user. This release adds native AP startup snapshots of GDTR, task register (STR), and RSP, and a new read-only smptss command. No GDT/TSS/IST installation is attempted. This is the evidence-gathering stage before dedicated TSS and exception stacks.

The code samples registers on EACH discovered native AP; no fixed four-CPU assumption. It does not use allocation or managed code on APs. It does not enable external interrupts or managed AP execution. GDT presence is not TSS readiness; a nonzero task register alone cannot certify a valid TSS descriptor or IST.

Installation: put Cosmos-0-0-99.zip in Downloads and run UpdateAndRun.bat. In QEMU run smpgs, smpidt, smptss, smpsoftirq.

Verification: ZIP and XML structural checks. Windows build, QEMU and hardware TR observations pending. Do not commit until tests pass.
