Cosmos OS 0.0.94 - Native GS retry correction

The real four-CPU QEMU test saw 3 native APs online, but all GS statuses
remained pending (0). The AP binding was inserted once before the native
mailbox loop, ahead of BSP CPU-block publication. This correction moves
the binding inside the loop, so early attempts retry after publication.
No managed AP code is enabled.

The first installation can use BootstrapCosmos-0-0-94.bat, which installs
the isolated fix first and then calls UpdateAndRun.bat. Subsequent updates
use UpdateAndRun.bat as normal.

Test QEMU with smpgs; status 1 = verified, 0 = pending, 2 = rejected.
A status of 2 may indicate a foreign GS base and must not be overridden.

Full Windows build and QEMU unverified at packaging time.
