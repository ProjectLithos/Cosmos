Cosmos 0.0.87 -- Native AP CPU-local GS integration (development checkpoint)

* Uses the live native AP mailbox loop in src/Cosmos.Kernel/Bootstrap/smp.c.
* Installs GS base only on x86-64 APs, after CPU topology publication.
* Preserves nonzero pre-existing GS values; never writes BSP GS.
* No managed code on APs. Managed SMP remains OFF.
* Native host tests simulate 1/2/4/8 CPUs and varied BSP indices.
* tools/ApplySmpGs87.ps1 is idempotent and fails if smp.c layout differs.
* Full Windows build, runtime GS MSR behaviour, and QEMU are NOT verified here.
* No commit until the full runtime milestone is proven to work.
