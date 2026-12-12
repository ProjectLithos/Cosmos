Cosmos OS 0.0.98 - Native AP-local IDT layout/ownership audit

Confirmed by user's QEMU test: 0.0.97 builds and works. This package DOES NOT enable managed APs, IF, external interrupts, or exception dispatch.

New read-only command: smpidt
- Enumerates actual discovered CPU count; skips BSP and handles one-CPU guests.
- Requires online AP, correct observed APIC ID, verified native GS and IF disabled.
- Checks the 256 * 16-byte x86-64 IDT footprint (IDTR limit 4095), nonzero 16-byte-aligned base, and a distinct IDT address for each AP.
- Does not dereference IDT addresses, modify interrupt state or claim correctness of gates, TSS/IST, exceptions, stack isolation, or managed runtime.
- Reports a separate PASS/FAIL per discovered AP; no hard-coded 4-CPU assumption.

Start with UpdateAndRun.bat. In QEMU run: smpgs, smpirq, smpprereq, smpidt, smpsoftirq.

Important: New code is inserted into SmpCommands.cs through an idempotent precompile step, not a wholesale replacement. Project code may not be fully present in cumulative ZIP.

Host verification: package integrity and XML syntax; Windows build and QEMU smpidt still need to be run. No commit.
