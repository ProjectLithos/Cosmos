Cosmos OS 0.0.82 — x64 page-table entry foundation, user mapping manifest, frame-ownership ledger and bounded IPC transport

Based on ProjectLithos/Cosmos Multi-Kernel-Development commit 8809a53696ec54d85138e640c54f397e3d132692 (0.0.79).
This is a CUMULATIVE delta: includes 0.0.80 and 0.0.81 source and test files.

Added:
- X64PageTableEntry: 4-level page-index decoding, PTE creation and strict decoding for 4 KiB pages, configurable physical address width, user/writable/NX permission rules, W^X rejection and unsupported-NX fail closed.
- UserMappingTable: sorted fixed-capacity virtual map declarations, range overlap checks, intra-space physical alias rejection, exact unmaps, and full-buffer permission coverage checks.
- PhysicalFrameOwnershipTable: bounded physical-frame ownership ledger that rejects overlapping claims across owners, requires exact owner/region releases, and supports ownership queries.
- BoundedIpcMailbox: preallocated FIFO frames, complete-frame validation, copy-on-send, short-buffer-safe receive, explicit backpressure and payload scrubbing on dequeue.
- Two new mandatory host test programs exercising paging and mailbox behavior; earlier architecture, IPC and memory contract test projects remain mandatory.

The package does NOT provide:
- A CR3 switch, x86 page-table memory allocation, page-table writes, physical frame zeroing, hardware TLB invalidation, ring-3 process entry, syscall entry/exit or page-fault handler.
- Real service isolation, concurrent IPC synchronization, authenticated identity, or a microkernel boot mode.
- Managed SMP execution, runtime TLS, GC coordination validation, or hybrid kernel switching.

Safety boundaries:
- Existing monolithic build behavior is unchanged; these additions are architecture-neutral managed contracts only.
- Do NOT promote KernelCapability.AddressSpaceIsolation, SyscallEntry, UserModeExecution, InterprocessCommunication or IsolatedServiceHosting just because these contracts compile.
- The memory manifest and ownership ledger must be integrated with one synchronized kernel-global physical allocator and the per-process page-table walker before any untrusted code can execute.
- The IPC mailbox must be owned by a real service manager, accessed only via kernel-validated syscall copies, and synchronized before multicore use.
- AMD64 4-level mode, NX support, and physical address bit width MUST be detected rather than assumed when entering actual hardware implementation.

Verification:
- ZIP name + manifest and cumulative file content checked by package builder.
- Static source/whitespace and XML syntax checks performed in generating environment.
- Windows .NET compilation, five host test programs, and actual QEMU boot are NOT verified here.

Installation:
1. Save Cosmos-0-0-82.zip under the Windows Downloads folder.
2. Run UpdateAndRun.bat (auto-install, rebuild/audit, host contract tests, and QEMU only if successful).
3. After a clean run, use UpdateAndRun.bat commit.
