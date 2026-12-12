Cosmos OS 0.0.104 - Native nested breakpoint exception test

Adds a seventh dedicated stack to each AP: one RSP0 plus IST1..IST6.
An explicitly armed #BP (vector 3) executes inside a native F2 handler.
F2 executes on IST5; #BP executes on IST6 and IRETQ resumes F2 on IST5.
The smpbplive command checks a fresh exception counter and the actual BP
handler RSP inside the CPU-owned IST6 stack on every discovered AP.

Run smpgs, smpist, smpistverify, smpistlive, then smpbplive.
Tests 1/2/4/8 CPU topology dynamically; APIC lookup for this test 0..255.
No managed AP execution, hardware IRQ preemption, GC cross-CPU operation,
or production exception dispatcher is enabled by this milestone.

Host tests and package checks do NOT prove QEMU execution. If QEMU fails to
boot, use previous update backups. No git commit required.
