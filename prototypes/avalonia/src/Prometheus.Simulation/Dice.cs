using System.Buffers.Binary;
using System.Security.Cryptography;
using System.Text;

namespace Prometheus.Simulation;

/// <summary>
/// Dice fixed by the seed and every action committed so far, so repeating a decision repeats its rolls.
/// </summary>
public sealed class Dice(long seed)
{
    public string History { get; private set; } = Hex($"prometheus-m0|{seed}");

    /// <summary>The draws for one action, from 0 to 99. Taking them does not change the history.</summary>
    public Func<int> DrawsFor(string record)
    {
        var history = History;
        var n = 0;
        return () =>
        {
            var number = BinaryPrimitives.ReadUInt32BigEndian(Hash($"draw|{history}|{record}|{n++}"));
            return (int)((number * 100UL) >> 32);
        };
    }

    public void Commit(string record) => History = Hex($"next|{History}|{record}");

    private static string Hex(string text) => Convert.ToHexStringLower(Hash(text));

    private static byte[] Hash(string text) => SHA256.HashData(Encoding.UTF8.GetBytes(text));
}
