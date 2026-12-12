Cosmos OS 0.0.109 - AP-native thread-context snapshots (cumulative)

This milestone records AP-owned native worker stack/GS/APIC identity after
CPU-local GS and handoff108 have been validated. It publishes that record with
release/acquire atomic ordering and a read-only BSP inspection API.

New shell command: smpattach
Expected on 4 vCPUs: [SMP ATTACH] PASS AP native thread-context snapshots=3/3

IMPORTANT: This is not managed NativeAOT thread attachment, stack registration,
GC root publication, safepoint handling, or multi-CPU managed execution.
The managed AP entry gate remains permanently denied. The stack value is a
snapshot, NOT a validated stack region or stack bounds. No native GS is
changed after handoff preflight; no managed AP C# calls occur.

The update preserves the cumulative package installer workflow.
No GitHub commit is made. Hardware tests require a Windows/QEMU run.
