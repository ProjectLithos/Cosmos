Cosmos OS 0.0.100 — native x86-64 AP-local TSS and exception stacks

New native Bootstrap/smp_tss100.c creates a per-CPU cloned GDT, appends a 64-bit available TSS descriptor, installs task register through LTR, and validates SGDT/STR. Each AP has one 16KiB ring0 stack and four independent 16KiB IST stacks for double fault, NMI, machine check, and page fault. The existing software/hardware test IDT builders set IST selectors for those vectors before LIDT. IF remains disabled. An unsupported preexisting GDT is rejected without changing registers (status 2).

New smpist command reports status per discovered AP (1 success, 2 unsafe layout, 3 register verification mismatch), GDT, TSS selector and individual stack tops; uses actual discovered CPU count. Existing smptss remains a separate snapshot audit. No managed AP execution or managed GC/scheduler changes.

Install using UpdateAndRun.bat from Downloads, then run smpgs, smpidt, smptss, smpist, smpsoftirq. The host TSS unit test verifies descriptor layout and independent stacks, but cannot test privileged LGDT/LTR or real exception entry. Hardware exceptions should NOT be deliberately triggered until a dedicated guarded test handler exists.

This provisional IDT still uses fatal handlers. TSS/IST does not establish general exception dispatch, full stack protection, or managed SMP readiness. No commit before QEMU verification.
