using System.Runtime.InteropServices.JavaScript;

namespace Prometheus.Player.Browser;

/// <summary>What the player app needs from the web page around it. The other half is wwwroot/platform.js.</summary>
internal static partial class Page
{
    public static PadState? ReadPad() =>
        Pad() is [var buttons, var x, var y, var scroll] ? new PadState((PadButtons)(int)buttons, x, y, scroll) : null;

    /// <returns>The buttons as <see cref="PadButtons"/>, then the sticks, or null when there is no gamepad.</returns>
    [JSImport("readPad", "platform")]
    [return: JSMarshalAs<JSType.Array<JSType.Number>>]
    private static partial double[]? Pad();

    [JSImport("saveFile", "platform")]
    public static partial Task<string> SaveFile(string name, string text);

    [JSImport("loadBattle", "platform")]
    public static partial string? LoadBattle();

    [JSImport("keepBattle", "platform")]
    public static partial void KeepBattle(string battle);
}
