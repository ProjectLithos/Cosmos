Cosmos OS 0.0.89 — build repair for GS diagnostics

Cause: Cosmos.Kernel.System/Diagnostics/SmpGsDiagnostics.cs uses the .NET
LibraryImport source generator, but the project explicitly disabled unsafe
compilation, producing CS0227 and SYSLIB1062 in the user's 0.0.88 build.

Fix: AllowUnsafeBlocks=true in Cosmos.Kernel.System.csproj. The GS diagnostic
and the native AP code are unchanged. A preflight check now rejects this
configuration mismatch before building all Cosmos packages.

Install: place Cosmos-0-0-89.zip into Downloads and run UpdateAndRun.bat.
If the build and QEMU boot succeed, run smpgs inside DevKernel and share its
actual result. No commit until the milestone is verified in QEMU.

Verification in preparation: ZIP integrity, XML parse, source consistency.
Full .NET compile and QEMU hardware verification not available here.
