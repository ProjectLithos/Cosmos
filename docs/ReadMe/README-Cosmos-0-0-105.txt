Cosmos OS 0.0.105 - native exception frame capture
Run UpdateAndRun.bat, then smpistlive, smpbplive, smpframe.
The x86 #BP handler records hardware-pushed RIP, CS, RFLAGS and prior RSP on the dedicated IST6 stack.
The test rejects missing CPU-local foundations and checks previous RSP belongs to the IST5 handler.
No managed secondary-CPU execution or production exception recovery is enabled.
Windows and QEMU results require user verification.
