Cosmos 0.0.84 — native per-CPU startup integration (DEVELOPMENT CHECKPOINT)

Priority 1: per-CPU runtime blocks
- Wire native topology publication/validation into actual kmain SMP startup.
- Strict BSP-first logical indexing; detect duplicate hardware APIC identities.
- Update native-online snapshot independently of managed-ready state.
- Fail closed before user kernel entry if BSP identity is inconsistent.
- New read-only managed diagnostics for verification and live native online state.
- Run host native tests for 1, 2, 4 and 8 CPUs with varied BSP position.

Priority 2: managed application processor startup
- Not enabled. The current AP workers have no managed thread TLS/GC roots,
  CPU-local interrupt/exception state or supported GC rendezvous.
- No AP is allowed to enter managed code, regardless of native-online state.

Native clang tests are a mandatory launch gate in UpdateAndRun.bat.
These are synthetic topology tests, not a real QEMU run. No commits until
both milestones are actually boot- and runtime-verified.

Build and QEMU testing on the user's Windows host remain outstanding.
