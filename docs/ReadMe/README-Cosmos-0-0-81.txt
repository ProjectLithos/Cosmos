Cosmos OS 0.0.81 - x64 user-memory validation contract

This cumulative package includes the 0.0.80 IPC frame codec and host tests.
New in 0.0.81:
- Add overflow-safe x64 48-bit lower-half user address and mapping validator.
- Enforce 4 KiB mapping alignment, unmapped null page policy, known rights, and W^X policy.
- Add independent host-side memory contract test project (48 assertions).
- Make architecture, IPC, and memory tests mandatory before QEMU launch.

IMPORTANT: This is a numeric layout/permission-policy validator. It does not
create page tables, enforce hardware protections, isolate processes, enter
user mode, or implement syscall dispatch. Those remain later milestones.
The caller must establish the paging mode and validate ownership, mapped pages,
U/S, NX, aliasing and lifetime before accepting a user pointer.

Applied by UpdateAndRun.bat; no separate patch script required.
This package has not been compiled or boot-tested on the Windows development host.
