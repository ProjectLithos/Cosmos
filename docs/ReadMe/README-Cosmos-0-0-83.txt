Cosmos 0.0.83 - Native per-CPU runtime block groundwork (UNVERIFIED DEVELOPMENT UPDATE)

Against ProjectLithos/Cosmos Multi-Kernel-Development as of commit 8809a536.
Cumulative: includes the earlier 0.0.80-0.0.82 host contract changes.

Added:
- Native per-logical-CPU identity blocks with unique BSP-first numbering,
  regardless of Limine's BSP array index.
- Publication of stable CPU block metadata using atomic release/acquire.
- Read-only managed diagnostic bridge (no AP managed entry).
- A deliberately fail-closed managed AP entry gate. No AP can execute managed
  code until its own stack, TLS, interrupt entry/exit, exception state, scheduler
  and multicore GC rendezvous are implemented and tested.
- Portable native test exercising identity remapping, block validity, and gate.

Verified locally on a development host:
  clang -std=c11 -Wall -Wextra -Werror -pedantic \
      src/Cosmos.Kernel/Bootstrap/smp_runtime_blocks.c \
      tests/NativeSmpRuntime/test.c -o native-test && ./native-test
  PASS: native logical CPU blocks, BSP remapping and managed AP fail-closed gate

NOT verified: Windows full Cosmos build, NativeAOT symbols, QEMU boot.
NOT IMPLEMENTED: GS-base installation, AP context-switch register staging,
secondary-CPU managed runtime startup, per-CPU IRQ timer, cross-core GC safety.
This is neither a completed priority 1 nor priority 2. Do not commit as a
completed milestone until both runtime objectives have genuinely passed tests.
