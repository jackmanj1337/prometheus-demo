using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Media.Imaging;
using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Editor.Tests;

/// <summary>The battle preview and the skins, through the window.</summary>
public sealed class PreviewTests
{
    private static Script Full => Json.ReadScripts(File.ReadAllText(Screen.Shared("action-scripts.json")))
        .Single(s => s.Id == "FULL_win_from_start");

    /// <summary>Play a script with the pointer, then save the log through the interface.</summary>
    private static string PlayByHand(Screen screen, Script script, Action<int>? before = null)
    {
        screen.Type("Seed", $"{script.Seed}");
        screen.Click("Reset battle");
        screen.SkipEvents();
        foreach (var (i, action) in script.Actions.Index())
        {
            before?.Invoke(i);
            if (action.Do == ActionKind.EndPhase)
            {
                screen.EndTurn();
                continue;
            }
            var units = screen.All<PreviewView>().Single().Session.Battle.Units;
            var from = units.Single(u => u.Unit.Id == action.Unit).Tile;
            screen.ClickTile(from.Column, from.Row);
            screen.ClickTile(action.To!.Value.Column, action.To.Value.Row);
            screen.Click(action.Do switch
            {
                ActionKind.Attack => $"Attack {units.Single(u => u.Unit.Id == action.Target).Unit.Name}",
                ActionKind.Seize => "Seize",
                _ => "Wait",
            });
            if (action.Do != ActionKind.Attack) continue;
            screen.Click("Attack"); // The forecast's own button.
            screen.SkipEvents();
        }
        screen.SkipEvents();
        screen.NextFile = screen.Temp("log.json");
        screen.Click("Save log…");
        return File.ReadAllText(screen.NextFile);
    }

    [AvaloniaFact]
    public void A7_and_L1_the_full_battle_played_by_hand_gives_the_runners_log_in_every_skin()
    {
        using var screen = new Screen();
        screen.Click("Play");
        var expected = Json.Write(Full.Play(SuppliedContent.ReferencePack()));
        Assert.Equal(expected, PlayByHand(screen, Full));
        Assert.Contains("Victory for allies", screen.Text);
        screen.Capture("preview-won");

        // Change the skin in the middle of a battle.
        string[] skins = ["alternate", "missing-image", "default"];
        Assert.Equal(expected, PlayByHand(screen, Full, i => screen.Choose("Skin", skins[i % skins.Length])));
    }

    [AvaloniaFact]
    public void Skins_change_the_look_and_a_missing_image_is_announced()
    {
        using var screen = new Screen();
        screen.Click("Play");
        Assert.DoesNotContain("could not be loaded", screen.Text);
        screen.Choose("Skin", "alternate");
        screen.Capture("skin-alternate");
        screen.Choose("Skin", "missing-image");
        screen.Capture("skin-missing-image");
        Assert.Contains("units/does_not_exist.png could not be loaded", screen.Text);
        Assert.Null(screen.Board.Skin!.Sprite("mage"));
        Assert.NotNull(screen.Board.Skin.Sprite("captain"));
        screen.Click("Return to editor");
        Assert.Contains("could not be loaded", screen.Text);
    }

    [AvaloniaFact]
    public void An_unusable_skin_is_refused_and_the_current_one_stays()
    {
        using var screen = new Screen();
        var skin = screen.Board.Skin;
        screen.NextFile = screen.Temp("bad-skin.json");
        File.WriteAllText(screen.NextFile, "{}");
        screen.Click("Load skin…");
        Assert.Contains("bad-skin could not be used as a skin", screen.Text);
        Assert.Same(skin, screen.Board.Skin);
        Assert.Equal("default", screen.Find<ComboBox>("Skin").SelectedItem);
        screen.NextFile = Screen.Shared("art", "skin-alternate.json");
        screen.Click("Load skin…");
        Assert.Equal("Alternate", screen.Board.Skin!.Name);
    }

    [AvaloniaFact]
    public void Only_a_whole_number_is_a_seed_and_the_next_battle_keeps_it()
    {
        using var screen = new Screen();
        screen.Click("Play");
        screen.Type("Seed", "two");
        screen.Click("Reset battle");
        Assert.Contains("Enter a whole number", screen.Text);
        screen.Type("Seed", "-77");
        screen.Click("Reset battle");
        Assert.Contains("seed -77", screen.Text);
        screen.Click("Return to editor");
        screen.Click("Play");
        Assert.Contains("seed -77", screen.Text);
    }

    [AvaloniaFact]
    public void Cancelling_a_move_leaves_the_battle_as_it_was()
    {
        using var screen = new Screen();
        screen.Click("Play");
        screen.SkipEvents();
        var session = screen.All<PreviewView>().Single().Session;
        var before = Json.Write(session.Log);
        screen.ClickTile(0, 6);
        screen.ClickTile(0, 4);
        Assert.Equal(new Tile(0, 4), session.Scene().Units[0].Tile);
        screen.Click("Cancel move");
        Assert.Equal(new Tile(0, 6), session.Scene().Units[0].Tile);
        Assert.Equal(before, Json.Write(session.Log));
    }

    [AvaloniaFact]
    public void A_number_too_large_for_the_rules_stops_the_battle_but_not_the_editor()
    {
        using var screen = new Screen();
        screen.Copy.Edit("Absurd", screen.Copy.Pack.ChangeUnit("lancer", u => u with { Skl = int.MaxValue }));
        screen.Click("Play");
        screen.SkipEvents();
        screen.EndTurn();
        Assert.Contains("a number in the pack is too large", screen.Text);
        screen.Click("Return to editor");
        Assert.True(screen.Find<Button>("Play").IsEffectivelyEnabled);
    }

    [AvaloniaFact]
    public void A_unit_stands_on_its_tile_with_frame_line_26_at_the_bottom()
    {
        using var screen = new Screen();
        screen.Click("Play");
        screen.SkipEvents();
        screen.ClickTile(7, 7); // Keep the cursor away from the unit being measured.
        var frame = screen.Window.CaptureRenderedFrame()!;
        var sprite = new Bitmap(Screen.Shared("art", "units", "knight__cyan.png"));
        var centre = screen.Board.TranslatePoint(screen.Board.CentreOf(new Tile(0, 6)), screen.Window)!.Value;
        var next = screen.Board.TranslatePoint(screen.Board.CentreOf(new Tile(1, 6)), screen.Window)!.Value;
        var scale = (next.X - centre.X) / 16;
        Assert.Equal(Math.Round(scale), scale); // Whole pixels, so the art stays sharp.

        var matched = 0;
        for (var y = 18; y < 26; y++) // Below the health shown in the top corner.
            for (var x = 8; x < 24; x++)
                if (Pixel(sprite, x, y) is { A: 255 } wanted)
                {
                    var at = new PixelPoint(
                        (int)(centre.X + (x - 16 + 0.5) * scale), (int)(centre.Y + (8 - 26 + y + 0.5) * scale));
                    Assert.Equal(wanted, Pixel(frame, at.X, at.Y));
                    matched++;
                }
        Assert.True(matched > 30, $"Only {matched} pixels compared.");

        // The team ring shows beside the sprite's feet.
        var ring = Pixel(frame, (int)(centre.X - 6.2 * scale), (int)(centre.Y + 5.2 * scale));
        Assert.Equal(Avalonia.Media.Color.Parse("#1e78c8"), ring);
    }

    private static unsafe Avalonia.Media.Color Pixel(Bitmap bitmap, int x, int y)
    {
        uint value;
        bitmap.CopyPixels(new PixelRect(x, y, 1, 1), (nint)(&value), 4, 4);
        var bytes = (byte*)&value;
        return bitmap.Format == Avalonia.Platform.PixelFormat.Bgra8888
            ? Avalonia.Media.Color.FromArgb(bytes[3], bytes[2], bytes[1], bytes[0])
            : Avalonia.Media.Color.FromArgb(bytes[3], bytes[0], bytes[1], bytes[2]);
    }
}
