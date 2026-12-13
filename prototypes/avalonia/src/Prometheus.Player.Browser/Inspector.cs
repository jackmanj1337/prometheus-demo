using System.Runtime.InteropServices.JavaScript;
using System.Text.Json;
using System.Text.Json.Serialization;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.VisualTree;
using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Player.Browser;

/// <param name="Box">Left, top, width and height in the app's units, which are CSS pixels.</param>
internal sealed record SeenItem(string Text, double[] Box, bool Button, bool Enabled, bool Focused);

/// <param name="Seed">What is typed on the start screen.</param>
/// <param name="Tile">The size of a tile on screen.</param>
/// <param name="Corner">The middle of tile (0,0).</param>
internal sealed record Seen(double Width, double Height, IReadOnlyList<SeenItem> Items, string? Seed, string? Step, int[]? Cursor, double? Tile, double[]? Corner);

/// <summary>
/// Lets a test outside the browser see what is drawn, because the page is one canvas with no elements to find.
/// It only looks. A page script reaches it as <c>prometheus</c>.
/// </summary>
internal static partial class Inspector
{
    /// <summary>Every visible word and button, and where the map is.</summary>
    [JSExport]
    internal static string Look()
    {
        if (Application.Current?.ApplicationLifetime is not ISingleViewApplicationLifetime { MainView: { } view }
            || TopLevel.GetTopLevel(view) is not { } top) return "null";
        double[] Box(Control control)
        {
            var corner = control.TranslatePoint(default, top) ?? default;
            return [corner.X, corner.Y, control.Bounds.Width, control.Bounds.Height];
        }
        var shown = view.GetVisualDescendants().OfType<Control>().Where(c => c.IsEffectivelyVisible).ToList();
        var items = shown.Select(control => control switch
        {
            Button { Content: string text } b => new SeenItem(text, Box(b), true, b.IsEffectivelyEnabled, b.IsFocused),
            Button { Content: TextBlock words } b => new SeenItem(words.Text ?? "", Box(b), true, b.IsEffectivelyEnabled, b.IsFocused),
            TextBlock words => new SeenItem(words.Text ?? "", Box(words), false, true, false),
            _ => null,
        }).OfType<SeenItem>().ToList();

        var board = shown.OfType<BoardView>().FirstOrDefault(b => b is { Scene: not null, Skin: not null });
        var middle = board?.TranslatePoint(board.CentreOf(new Tile(0, 0)), top);
        var next = board?.TranslatePoint(board.CentreOf(new Tile(1, 0)), top);
        var battle = shown.OfType<BattleView>().FirstOrDefault();
        return JsonSerializer.Serialize(new Seen(top.ClientSize.Width, top.ClientSize.Height, items, shown.OfType<TextBox>().FirstOrDefault()?.Text, battle?.Session.Step.ToString(),
            board?.Scene!.Cursor is { } cursor ? [cursor.Column, cursor.Row] : null,
            next?.X - middle?.X, middle is { } m ? [m.X, m.Y] : null), SeenJson.Default.Seen);
    }

    /// <summary>Play one shared script with the rules in this page, as the headless runner does, and give its log.</summary>
    [JSExport]
    internal static string RunScript(string pack, string scripts, string id) =>
        Json.Write(Json.ReadScripts(scripts).Single(script => script.Id == id)
            .Play(PackFile.Open(pack).Pack ?? throw new ArgumentException("The pack cannot open.")));
}

[JsonSerializable(typeof(Seen))]
internal sealed partial class SeenJson : JsonSerializerContext;
