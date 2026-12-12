Cosmos OS v0.0.112 cumulative repair

Fix: v0.110/v0.111 added three MSBuild PowerShell script paths containing an embedded TAB instead of the backslash-t in ..\..\tools.
Affected:
 - examples/DevKernel/Directory.Build.targets
 - src/Cosmos.Kernel/Directory.Build.targets
 - src/Cosmos.Kernel.System/Cosmos.Kernel.System.csproj

All original native SMP and smpgcboundary changes retained. No changes to C, C#, tests or PowerShell scripts.
Apply using UpdateAndRun.bat; then run smpattach, smpmanaged, smppark, smpgcboundary.
Local checks: package manifest matches filename, XML parses, no tab bytes in MSBuild files, ZIP CRC passes.
Windows build and QEMU runtime still require validation. No Git commit.
