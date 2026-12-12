Cosmos OS 0.0.90 - GS compilation and analyzer corrections

Fix 1: Windows PowerShell 5.1 sometimes unwraps a single pipeline result.
TestSmpGsCompileConfiguration.ps1 now forces the result to be an array before
accessing Count. This prevents a preflight crash before the build starts.

Fix 2: Cosmos.Kernel.System tracks public API through RS0016. The 0.0.88
SmpGsDiagnostics class and Status(uint) method were absent from the tracked API.
EnsureSmpGsPublicApi90.ps1 inserts exactly these two entries into the existing
PublicAPI.Unshipped.txt, idempotently, retaining existing text and providing
a first-run backup at PublicAPI.Unshipped.txt.cosmos-smp90.bak.

The controller runs this API registration and the preflight before the lengthy
package build. Analyzer warnings and errors are not suppressed.

No native GS-binding logic changed. Managed AP code remains disabled.

Validation: package content/ZIP integrity, exact original source matching, and
preflight static checks. Full dotnet build and QEMU are not available here.
Please run UpdateAndRun.bat, then `smpgs` in QEMU if boot succeeds.
Do not commit until the completion criteria are met.
