Cosmos OS 0.0.80 — bounded IPC wire contract and mandatory host tests

Base: Multi-Kernel-Development version 0.0.79.
Delivery: Incremental Cosmos-0-0-80.zip accepted by UpdateAndRun.bat.

Implemented:
- Stable little-endian IPC frame format: magic, version, reserved flags,
  operation, payload length and correlation ID.
- 64 KiB maximum message payload, exact-length validation, reserved-value
  rejection, no allocation in TryWrite/TryRead and no writes on failure.
- Dedicated standalone .NET 10 IPC contract test project exercising valid,
  malformed, zero-length, maximum-size and truncated frames.
- UpdateAndRun.bat now gates QEMU on both existing architecture-contract
  tests and the new IPC contract tests, after the build/diagnostics audit.

IMPORTANT LIMITATIONS:
- This implements a SERIALIZATION contract only; it DOES NOT implement
  process isolation, user-mode IPC, message delivery, syscalls or service hosting.
- Sender identity and authorization MUST come from a future trusted kernel
  transport, never the untrusted message body.
- Caller must validate and safely copy userspace memory before calling codec.
- Do not report Microkernel or Hybrid as bootable from these changes alone.

Testing:
- Static archive validation only in this environment. Host dotnet build and
  QEMU execution are not available here.
- Run UpdateAndRun.bat on Windows. It will build, audit, execute both contract
  projects, and only then launch QEMU.
- On failure, previous ISO is retained and QEMU must not be launched.

Next milestone: protected user address-space switching and a syscall entry
mechanism, followed by a bounded, kernel-owned IPC endpoint transport.
