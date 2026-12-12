Cosmos 0.0.85 - native DevKernel C99 build correction

The 0.0.84 boot path called __cosmos_smp_cpu_started and
__cosmos_smp_bsp_index without declarations. Add their typed declarations
to Bootstrap/kmain.h. Both are defined by Bootstrap/smp.c.

The update is cumulative over 0.0.84, including its SMP native blocks
and host tests; 0.0.84 need not be installed first.

After installing through UpdateAndRun.bat, ensure x64 DevKernel ISO
is built, boots in QEMU, and native SMP diagnostic says PASS.
No managed AP execution is enabled. Do not commit until verified.
