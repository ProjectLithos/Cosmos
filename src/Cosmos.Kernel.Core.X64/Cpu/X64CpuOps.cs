using Cosmos.Kernel.Core.CPU;
using Cosmos.Kernel.Core.IO;
using Cosmos.Kernel.Core.X64.Bridge;

namespace Cosmos.Kernel.Core.X64.Cpu;

internal class X64CpuOps : ICpuOps
{
    public void Halt() => InternalCpu.Halt();

    public void DisableInterrupts() => InternalCpu.DisableInterrupts();

    public void EnableInterrupts() => InternalCpu.EnableInterrupts();

    /// <summary>
    /// TSC (Time Stamp Counter) frequency in Hz.
    /// Default is 1 GHz as a reasonable estimate for modern CPUs.
    /// Calibrated during kernel initialization using PIT as reference.
    /// </summary>
    public static long TscFrequency { get; private set; } = 1_000_000_000;

    /// <summary>
    /// Gets whether the TSC frequency has been calibrated.
    /// </summary>
    public static bool IsTscCalibrated { get; private set; }

    /// <summary>
    /// Reads the Time Stamp Counter (TSC).
    /// Returns a 64-bit value representing CPU cycles since reset.
    /// </summary>
    public static ulong ReadTSC() => X64CpuNative.ReadTsc();

    // Native import lives in Cosmos.Kernel.Core.X64/Bridge/Import/X64CpuNative.cs.

    /// <summary>
    /// Calibrates the TSC frequency using the PIT as a reference, with or without interrupts.
    /// Must be called before any code accesses Stopwatch.Frequency.
    /// Keeps the default when the PIT does not count.
    /// </summary>
    public static void CalibrateTsc()
    {
        ulong frequency = PitCalibration.MeasureFrequency(ReadTSC);
        if (frequency == 0)
        {
            Serial.Write("[TSC] WARNING: the PIT does not count; using default frequency\n");
            return;
        }

        TscFrequency = (long)frequency;
        IsTscCalibrated = true;
    }
}
