Cosmos 0.0.91 — preflight deadlock fix, PowerShell 5.1 stability, entry display

- UpdateAndRun.bat and QuickRun.bat print calling batch file; show selected and installed Cosmos ZIP versions.
- UpdateAndRun installs/builds the pending ZIP before running post-build preflight.
  Prior versions checked stale preflight before the updater ran, so a broken check blocked its own correction.
- Fixes TestSmpGsCompileConfiguration.ps1 so it does not access .Count on scalar PowerShell values.
- Post-build preflight still gates QEMU; diagnostic auditor still gates QEMU.
- Keeps the original update workflow; no kernel runtime changes in 0.0.91.

BOOTSTRAP NOTE: If an older UpdateAndRun.bat stops before applying this ZIP, run
UpdateAndBuild.bat once. It installs 0.0.91 before starting compilation.
Afterwards, use UpdateAndRun.bat normally.

This package is provisional until the Windows build, diagnostics and smpgs QEMU test pass.
