Cosmos OS 0.0.107 - Normalized native breakpoint exception records

- Adds vector (3) and synthesized error code (0) fields to actual native AP #BP
  snapshots. #BP does not push an architectural error code.
- Publishes both fields before the existing atomic breakpoint count signal.
- New opt-in QEMU command smpdispatch triggers a real exception through F2,
  checks per-AP vector/error, captured RIP/CS/flags, previous IST5 stack,
  active IST6 stack, and exact one-count increment.
- CPU count is runtime-detected, BSP index may vary; APIC indices >255
  explicitly blocked. Managed AP execution remains disabled.
- This is NOT a general-purpose exception dispatcher, page fault handler,
  or recovery framework. Faults without safe handlers still halt the AP.

Installation: Place Cosmos-0-0-107.zip in Downloads and run UpdateAndRun.bat.
Test: smpframe, smpdispatch, smpbplive, smpistlive
No Git commit until Windows build and QEMU verification.
