namespace Prometheus.Player;

/// <summary>What the computer, phone or browser running the player app has to provide.</summary>
public sealed record Platform
{
    /// <summary>The gamepads' state now, all of them together, or null when there are none.</summary>
    public Func<PadState?> ReadPad { get; init; } = () => null;

    /// <summary>Keep a log, given a suggested file name and its text, and say where it went.</summary>
    public Func<string, string, Task<string>> SaveLog { get; init; } = (_, _) => throw new IOException("This build cannot save files.");

    /// <summary>The battle kept for later, or null when there is none.</summary>
    public Func<string?> LoadBattle { get; init; } = () => null;

    /// <summary>Keep one battle for later, replacing the one before. Null when this build does not keep battles.</summary>
    public Action<string>? KeepBattle { get; init; }

    /// <summary>The name and text of a pack to open at the start.</summary>
    public (string Name, string Text)? Pack { get; init; }
    public long Seed { get; init; } = 1;
    public double Width { get; init; } = 1280;
    public double Height { get; init; } = 800;
}
