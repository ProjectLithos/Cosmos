Cosmos OS cumulative release 0.0.101

Fixes the MSB3073 failure in tools/ApplyNativeApIdt97.ps1 caused by the 0.0.100 TSS bootstrap code appearing between the SIMD setup and provisional IDT installer.

The patcher now recognises an already-installed IDT inside the AP startup function by operation ordering, not exact adjacent statements, and fails closed for invalid ordering or missing prerequisites.

Install: Place Cosmos-0-0-101.zip in Downloads, run UpdateAndRun.bat.
After QEMU boots, test smpgs, smpidt, smptss, smpist, smpsoftirq.

No changes to managed AP startup; never enable managed AP scheduling from this release.
Windows/MSBuild/QEMU verification requires actual target environment.
