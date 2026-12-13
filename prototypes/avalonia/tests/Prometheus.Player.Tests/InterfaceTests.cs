using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Player.Tests;

/// <summary>Menus, messages, layout and the start screen.</summary>
public sealed class InterfaceTests
{
    /// <summary>U1: walk through every kind of screen, check that nothing is cut off, and keep a picture.</summary>
    [AvaloniaTheory]
    [InlineData(1280, 800, Hand.Touch)]
    [InlineData(1280, 800, Hand.Gamepad)] // A gamepad adds a line of hints.
    [InlineData(844, 390, Hand.Touch)]
    [InlineData(844, 390, Hand.Gamepad)]
    public void U1_nothing_needed_is_cut_off(int width, int height, Hand hand)
    {
        using var screen = new Screen(hand, width, height);
        void Look(string name)
        {
            screen.Capture($"{hand}-{name}");
            screen.NothingIsCutOff();
        }
        Look("start");
        screen.Press("Start battle");
        Look("banner");
        screen.SkipEvents();
        Look("pick-unit");
        screen.Choose(new Tile(0, 7));
        Look("pick-tile");
        screen.Choose(new Tile(2, 5));
        screen.Press("Wait");
        screen.Choose(new Tile(1, 6));
        screen.Choose(new Tile(3, 4));
        Look("pick-action");
        screen.Press("Attack Lancer");
        Look("forecast");
        screen.Press("Attack");
        while (screen.Session.Step == PlayStep.Watching)
        {
            if (screen.Session.Replay.Current is StrikeMade strike) Look(strike.Hit ? "hit" : "miss");
            screen.Press("Next");
        }
        screen.OpenMenu();
        Look("menu");
        screen.Press("Back to battle");
        if (hand == Hand.Gamepad) screen.Send(Command.EndTurn);
        else screen.Press("End turn");
        Look("end-turn");
        screen.Press("End turn now");
        var most = 1;
        while (screen.Session.Step == PlayStep.Watching)
        {
            var shown = screen.Session.Replay.Exchange.Count;
            if (screen.Session.Replay.Current is ActionCommitted) Look("enemy-move");
            else if (shown > most) Look("enemy-strikes");
            else screen.NothingIsCutOff();
            most = Math.Max(most, shown);
            screen.Press("Next");
        }
        Look("next-turn");
        var log = screen.All<ScrollViewer>().Single(s => s.Name == "LogScroll");
        Assert.True(log.Offset.Y >= log.Extent.Height - log.Viewport.Height - 1, "The log does not show the latest events.");
    }

    /// <summary>Three targets at once, with a follow-up, is the most the reference units can ask of the layout.</summary>
    [AvaloniaTheory]
    [InlineData(1280, 800)]
    [InlineData(844, 390)]
    public void U1_the_fullest_screens_also_fit(int width, int height)
    {
        var pack = SuppliedContent.ReferencePack();
        Tile[] tiles = [new(0, 6), new(1, 6), new(4, 2), new(4, 1), new(5, 1), new(6, 2)];
        pack = pack with { Units = pack.Units.Select((unit, i) => unit with { Tile = tiles[i] }).ToList() };
        using var screen = new Screen(Hand.Gamepad, width, height, ("crowd.json", Json.Write(pack)));
        screen.Press("Start battle");
        screen.SkipEvents();
        screen.Choose(new Tile(4, 2));
        screen.Choose(new Tile(4, 2));
        Assert.Equal(["Attack Lancer", "Attack Archer", "Attack Keep Guard", "Wait", "Cancel move"], screen.Labels);
        screen.Capture("crowd");
        screen.NothingIsCutOff();
        screen.Press("Attack Lancer");
        screen.Send(Command.Next);
        Assert.Equal("archer", screen.Session.Aim!.Action.Target);
        screen.Press("Next target");
        Assert.Equal("keep_guard", screen.Session.Aim!.Action.Target);
        screen.Capture("crowd-forecast");
        screen.NothingIsCutOff();
    }

    [AvaloniaFact]
    public void A_screen_taller_than_it_is_wide_puts_the_words_below()
    {
        using var screen = new Screen(Hand.Touch, 390, 844);
        screen.Capture("start");
        screen.NothingIsCutOff();
        screen.Begin(1);
        screen.Capture("pick-unit");
        screen.NothingIsCutOff();
        screen.Choose(new Tile(1, 6));
        screen.Choose(new Tile(3, 4));
        screen.Press("Attack Lancer");
        screen.Capture("forecast");
        screen.NothingIsCutOff();
    }

    /// <summary>Windows often shows everything at 125 or 150 percent, and phones at 200 or 300.</summary>
    [AvaloniaTheory]
    [InlineData(1.25)]
    [InlineData(1.5)]
    [InlineData(2)]
    [InlineData(3)]
    public void U1_tiles_stay_large_enough_at_other_screen_scales(double scaling)
    {
        using var screen = new Screen(Hand.Touch, 844, 390);
        screen.Window.SetRenderScaling(scaling);
        screen.Begin(1);
        screen.Choose(new Tile(1, 6));
        screen.Capture($"scaled-{scaling * 100}");
        screen.NothingIsCutOff();
    }

    [AvaloniaFact]
    public void A_critical_and_a_defeat_are_clear()
    {
        using var screen = new Screen(Hand.Touch, 844, 390);
        screen.Begin(Screen.Script("C2_critical"));
        screen.Choose(new Tile(6, 3));
        screen.Choose(new Tile(6, 3));
        screen.Press("Attack Keep Guard");
        screen.Press("Attack");
        Assert.Equal((PopupKind.Critical, "CRITICAL -27"), (screen.Board.Scene!.Popup!.Kind, screen.Board.Scene.Popup.Text));
        Assert.Contains("critically hits", screen.Text);
        screen.Capture("critical");
        screen.NothingIsCutOff();
        screen.Press("Next");
        Assert.Equal("DEFEATED", screen.Board.Scene!.Popup!.Text);
        Assert.Contains(screen.Board.Scene.Units, u => u.Fallen);
        screen.Capture("defeated");
        screen.Press("Next");
        Assert.DoesNotContain(screen.Board.Scene!.Units, u => u.Sprite == "keep_guard");
    }

    [AvaloniaFact]
    public void Ending_a_turn_early_asks_first_and_a_press_on_the_map_closes_the_question()
    {
        using var screen = new Screen();
        screen.Begin(1);
        screen.Press("End turn");
        Assert.Contains("Captain, Blade, Mage can still act", screen.Text);
        screen.Press("Keep playing");
        Assert.Equal(PlayStep.PickUnit, screen.Session.Step);
        screen.Press("End turn");
        screen.Choose(new Tile(0, 6));
        Assert.Null(screen.Session.Selected);
        Assert.DoesNotContain("End turn now", screen.Labels);
        Assert.Equal(2, screen.Session.Battle.Events.Count);
    }

    [AvaloniaFact]
    public void A_gamepad_reaches_the_menu_from_an_empty_tile_and_jumps_between_units()
    {
        using var screen = new Screen(Hand.Gamepad);
        screen.Begin(1);
        Assert.Equal(new Tile(0, 6), screen.Board.Scene!.Cursor);
        screen.Send(Command.Next);
        Assert.Equal(new Tile(1, 6), screen.Board.Scene!.Cursor);
        screen.Send(Command.Previous);
        screen.Send(Command.Previous);
        Assert.Equal(new Tile(0, 7), screen.Board.Scene!.Cursor);
        screen.Send(Command.Confirm);
        Assert.DoesNotContain(screen.All<Button>(), b => b.IsFocused); // The cursor on the map is in use instead.
        screen.Send(Command.Back);
        screen.Choose(new Tile(2, 7));
        Assert.Contains("Back to battle", screen.Labels);
        screen.Send(Command.Back);
        Assert.DoesNotContain("Back to battle", screen.Labels);
    }

    [AvaloniaFact]
    public void Leaving_a_battle_asks_only_when_something_would_be_lost()
    {
        using var screen = new Screen();
        screen.Begin(1);
        screen.EndTurn();
        screen.SkipEvents();
        screen.OpenMenu();
        screen.Press("New battle");
        Assert.Contains("Leave this battle?", screen.Text);
        screen.Press("Leave");
        screen.Press("Start battle");
        screen.SkipEvents();
        screen.OpenMenu();
        screen.Press("New battle");
        Assert.Contains("Start battle", screen.Labels);
    }

    [AvaloniaFact]
    public void A_refused_pack_leaves_the_open_one_and_a_blocked_one_says_why()
    {
        using var screen = new Screen();
        void Open(string name, string text)
        {
            screen.Player.PickPack = () => Task.FromResult<(string, string)?>((name, text));
            screen.Press("Open a pack");
        }
        var files = Directory.GetFiles(Screen.Shared("broken-packs")).Where(f => Path.GetFileName(f) != "expected.json").ToList();
        Assert.Equal(14, files.Count);
        foreach (var file in files)
        {
            var (before, text) = (screen.Player.Check, File.ReadAllText(file));
            Open(Path.GetFileName(file), text);
            var refused = PackFile.Open(text).Pack is null;
            Assert.Equal(refused, ReferenceEquals(before, screen.Player.Check));
            Assert.Contains(refused ? "cannot open" : "cannot be played", screen.Text);
            if (!refused) Assert.False(screen.All<Button>().Single(b => b.Content as string == "Start battle").IsEffectivelyEnabled);
        }
        Open("good.json", SuppliedContent.ReferencePackText);
        screen.Press("Start battle");
        Assert.Equal(Json.Write(SuppliedContent.ReferencePack()), Json.Write(screen.Session.Pack));
    }

    [AvaloniaFact]
    public void A_seed_that_is_not_a_number_does_not_start()
    {
        using var screen = new Screen();
        screen.Press("Delete");
        screen.Press("Start battle");
        Assert.Contains("must be a whole number", screen.Text);
        screen.Press("7");
        screen.Press("+/-");
        screen.Press("Start battle");
        Assert.Equal(-7, screen.Session.Seed);
    }
}
