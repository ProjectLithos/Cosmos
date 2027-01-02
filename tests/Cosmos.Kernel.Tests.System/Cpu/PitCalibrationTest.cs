// This code is licensed under the BSD 3-Clause license (see LICENSE for details)

using Cosmos.Kernel.Core.X64.Cpu;
using NUnit.Framework;

namespace Cosmos.Kernel.Tests.System.Cpu;

[TestFixture]
[TestOf(typeof(PitCalibration))]
public class PitCalibrationTest
{
    private const double PitFrequency = 1_193_182;
    private const double NanosecondsPerSecond = 1e9;
    private const double Millisecond = 1e6;

    /// <summary>A Local APIC timer on a 24 MHz crystal, one on QEMU's 1 GHz bus, and two TSCs, in Hz.</summary>
    private static readonly double[] s_rates = [1_500_000, 62_500_000, 2_495_000_000, 5_700_000_000];

    /// <summary>
    /// A PIT and a counter on one simulated time. A read takes about a microsecond, and
    /// <see cref="Hold"/> says how long the CPU is held before each of them.
    /// </summary>
    private sealed class Machine(double rate)
    {
        private readonly Random _random = new(3592);
        private double _now = 12_345_678;

        /// <summary>From the rank of a read and the time, to how long the CPU is held, both in nanoseconds.</summary>
        public Func<int, double, double> Hold { get; init; } = static (_, _) => 0;
        public bool IsPitStopped { get; init; }
        public int Reads { get; private set; }

        public ulong Measure()
        {
            return PitCalibration.MeasureFrequency(ReadCounter, ReadPit);
        }

        private ulong ReadCounter()
        {
            Advance();
            return (ulong)(_now / NanosecondsPerSecond * rate);
        }

        private ushort ReadPit()
        {
            Advance();
            return IsPitStopped ? (ushort)4000 : (ushort)(ulong.MaxValue - (ulong)(_now / NanosecondsPerSecond * PitFrequency));
        }

        private void Advance()
        {
            _now += Hold(Reads++, _now) + 700 + (_random.NextDouble() * 600);
        }
    }

    [TestFixture]
    public class MeasureFrequency
    {
        [TestCaseSource(typeof(PitCalibrationTest), nameof(s_rates))]
        public void WhenTheCpuIsNeverHeld_GivesTheRate(double rate)
        {
            Assert.That(new Machine(rate).Measure(), Is.EqualTo(rate).Within(1).Percent);
        }

        /// <summary>At every read in turn, for less than the 55 ms the PIT takes to wrap, for just that, and for more.</summary>
        [Test]
        public void WhenTheCpuIsHeldOnce_GivesTheRate(
            [ValueSource(typeof(PitCalibrationTest), nameof(s_rates))] double rate,
            [Values(0.05, 1, 12, 30, 54.925, 60, 400)] double milliseconds)
        {
            Machine neverHeld = new(rate);
            neverHeld.Measure();

            for (int held = 0; held < neverHeld.Reads; held += held < 300 ? 1 : 97)
            {
                int rank = held;
                Machine machine = new(rate) { Hold = (read, _) => read == rank ? milliseconds * Millisecond : 0 };

                Assert.That(machine.Measure(), Is.EqualTo(rate).Within(1).Percent, $"held before read {rank}");
            }
        }

        [TestCaseSource(typeof(PitCalibrationTest), nameof(s_rates))]
        public void WhenTheCpuIsHeldAtEachOfTheFirstReads_GivesTheRate(double rate)
        {
            Machine machine = new(rate) { Hold = static (read, _) => read < 20 ? 60 * Millisecond : 0 };

            Assert.That(machine.Measure(), Is.EqualTo(rate).Within(1).Percent);
        }

        /// <summary>A host that runs the kernel for a slice, then other guests, over and over.</summary>
        [Test]
        public void WhenTheCpuIsShared_GivesTheRate(
            [ValueSource(typeof(PitCalibrationTest), nameof(s_rates))] double rate,
            [Values(0.3, 1, 3)] double slice,
            [Values(3, 15, 54.925, 57, 300)] double away)
        {
            double sliceEnd = 0;
            Machine machine = new(rate)
            {
                Hold = (_, now) =>
                {
                    if (now < sliceEnd)
                    {
                        return 0;
                    }

                    sliceEnd = now + ((away + slice) * Millisecond);
                    return away * Millisecond;
                }
            };

            Assert.That(machine.Measure(), Is.EqualTo(rate).Within(1).Percent);
        }

        [Test]
        public void WhenThePitStandsStill_GivesUp()
        {
            Machine machine = new(62_500_000) { IsPitStopped = true };

            Assert.That(machine.Measure(), Is.Zero);
        }
    }
}
