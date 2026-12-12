Cosmos OS 0.0.86 - optional conservative fast-build path

Install via UpdateAndRun.bat. After the first complete successful build and tests, use QuickRun.bat for source-unchanged Cosmos + DevKernel-only changes. QuickRun rechecks package inputs and staged binaries, runs DevKernel publish and required tests, then QEMU. Changed kernel sources or missing packages fall back to the full updater. The original full build remains unchanged. The cache does not prove SMP functionality or replace QEMU testing.
