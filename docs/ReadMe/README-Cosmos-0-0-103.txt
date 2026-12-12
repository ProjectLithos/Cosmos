Cosmos OS 0.0.103 — Live CPU-local IST5 verification

Extends the 0.0.100 AP-local TSS with a sixth dedicated 16 KiB stack,
addressed by IST5, for opt-in INT F2 execution on each native AP.

The F2 handler records its actual stack pointer, indexed by legacy APIC ID
0-255. The new smpistlive command runs the existing targeted software IRQ
verification then checks that every recorded RSP lies in its AP's IST5.
A TSS failure or unsupported APIC ID blocks test before interrupt delivery.

Test with: smpgs; smpist; smpistverify; smpistlive
Does not enable hardware IPIs, managed AP scheduling or managed GC SMP.
If boot fails, restore from update backups and use prior build.
