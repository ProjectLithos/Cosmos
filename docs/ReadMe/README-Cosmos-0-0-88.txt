Cosmos 0.0.88 — native AP GS memory verification

- Adds AP-only read of signature, logical CPU and APIC ID through GS-relative memory.
- Publishes verified status after successful AP execution. BSP GS is never touched.
- Provides 'smpgs' DevKernel shell command reporting each AP's status.
- Preserves managed-AP execution safety gate; no GC or scheduler activation on APs.
- Includes cumulative files from 0.0.87.

Verification: host-clang tests and x64 syntax verification only.
Mandatory acceptance: Windows zero-warning build, QEMU boot, smpgs PASS on every
actual online AP, then regression tests. No commit until these are complete.
