Cosmos OS 0.0.108 — Managed AP handoff preflight (guarded)

This is a preparatory milestone toward managed AP execution, not its activation.
Native APs independently verify their own logical identity and GS-relative CPU
block before publishing a release/acquire status. BSP can query those statuses.
The managed AP entry gate stays HARD-DISABLED until correct native-to-managed
thread attachment, TLS, GC safepoint rendezvous and scheduler integration exist.
Never call managed methods directly on the native AP mailbox worker yet.

New QEMU command: smpmanaged
Expected on four CPUs: [SMP MANAGED] PASS AP native handoff preflight=3/3
Existing smpdispatch, smpframe and smpistlive remain available.

Host tests cover 1/2/4/8 CPUs, varied BSP indices, foreign GS preservation,
wrong-owner denial and the managed-entry hard gate. No Git commit.
