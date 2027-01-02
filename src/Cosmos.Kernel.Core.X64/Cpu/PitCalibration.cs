// This code is licensed under the BSD 3-Clause license (see LICENSE for details)

using Cosmos.Kernel.Core.IO;

namespace Cosmos.Kernel.Core.X64.Cpu;

/// <summary>
/// Measures at boot how fast a free-running counter counts (the Local APIC timer, the TSC),
/// against channel 2 of the PIT. A hypervisor or the firmware can take the CPU away at any point
/// of the measure, and for longer than the PIT takes to wrap. The time the CPU was held is left
/// out of both counts, so it does not change the rate.
/// </summary>
internal static class PitCalibration
{
    /// <summary>The PIT's input clock in Hz.</summary>
    private const uint PitFrequency = 1_193_182;

    private const ushort Channel2Data = 0x42;
    private const ushort Command = 0x43;
    /// <summary>PIT command byte: channel 2, lobyte/hibyte access, mode 0, binary counting.</summary>
    private const byte ArmChannel2 = 0xB0;
    /// <summary>PIT command byte: latch the current count of channel 2 for read-back.</summary>
    private const byte LatchChannel2 = 0x80;

    /// <summary>System control port B: the gate of channel 2 and the speaker it drives.</summary>
    private const ushort SpeakerPort = 0x61;
    private const byte Channel2Gate = 0x01;
    private const byte SpeakerEnable = 0x02;

    /// <summary>PIT counts a measure adds up, 10 ms.</summary>
    private const uint MeasuredCounts = PitFrequency / 100;
    /// <summary>A poll that took more than this many times the shortest one is one the CPU was held in.</summary>
    private const ulong HeldFactor = 10;
    /// <summary>Polls made before the count starts, to know the shortest one.</summary>
    private const int WarmUpPolls = 64;
    /// <summary>Polls after which a measure is given up, many times what 10 ms take: the PIT stands still.</summary>
    private const int MaxPolls = 200_000;

    /// <summary>
    /// Measures a counter against the PIT. Boot-only, before a driver owns the speaker. Works
    /// with interrupts masked and without an interrupt controller.
    /// </summary>
    /// <param name="readCounter">Reads the counter, which counts up and does not wrap meanwhile.</param>
    /// <returns>The counter's frequency in Hz, or 0 when the PIT does not count.</returns>
    internal static ulong MeasureFrequency(Func<ulong> readCounter)
    {
        byte original = Native.IO.Read8(SpeakerPort);
        Native.IO.Write8(SpeakerPort, (byte)((original & ~SpeakerEnable) | Channel2Gate));
        try
        {
            // A count of 0 is 65536: the channel then runs through all its values, 55 ms a turn
            Native.IO.Write8(Command, ArmChannel2);
            Native.IO.Write8(Channel2Data, 0);
            Native.IO.Write8(Channel2Data, 0);
            return MeasureFrequency(readCounter, ReadChannel2);
        }
        finally
        {
            Native.IO.Write8(SpeakerPort, original);
        }
    }

    /// <summary>
    /// The measure itself, over any pair of counters. The two are read in turn, so each PIT count
    /// sits between two counts of the counter, which say how long that poll took. What passed
    /// between two PIT counts is added up only when neither poll was held.
    /// </summary>
    /// <param name="readCounter">Reads the counter to measure, which counts up.</param>
    /// <param name="readPit">Reads the PIT, which counts down through 16 bits.</param>
    /// <returns>The counter's frequency in Hz, or 0 when the PIT does not count.</returns>
    internal static ulong MeasureFrequency(Func<ulong> readCounter, Func<ushort> readPit)
    {
        ulong counted = 0;
        uint pitCounted = 0;
        ulong shortestPoll = ulong.MaxValue;

        ulong counter = readCounter();
        ulong lastPoll = ulong.MaxValue;
        ushort lastPit = 0;
        for (int i = 0; i < MaxPolls && pitCounted < MeasuredCounts; i++)
        {
            ushort pit = readPit();
            ulong nextCounter = readCounter();
            ulong poll = nextCounter - counter;
            shortestPoll = Math.Min(shortestPoll, poll);

            // One more than the shortest, for a counter slow enough to read the same twice
            ulong longestPoll = (shortestPoll + 1) * HeldFactor;
            if (i >= WarmUpPolls && lastPoll <= longestPoll && poll <= longestPoll)
            {
                counted += poll;
                pitCounted += (ushort)(lastPit - pit);
            }

            counter = nextCounter;
            lastPoll = poll;
            lastPit = pit;
        }

        return pitCounted < MeasuredCounts ? 0 : counted * PitFrequency / pitCounted;
    }

    private static ushort ReadChannel2()
    {
        Native.IO.Write8(Command, LatchChannel2);
        byte low = Native.IO.Read8(Channel2Data);
        byte high = Native.IO.Read8(Channel2Data);
        return (ushort)(low | (high << 8));
    }
}
