using System.Diagnostics;
using Avalonia.Headless.XUnit;
using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Player.Tests;

/// <summary>Whole battles through the real window, with simulated input.</summary>
public sealed class PlayTests
{
    private static readonly Pack Reference = SuppliedContent.ReferencePack();
    private static readonly Script Full = Screen.Script("FULL_win_from_start");

    private static string Expected(Script script) => Json.Write(script.Play(Reference));

    /// <summary>U2, A7 and A8 with each device alone. The log comes from the interface's own Save button.</summary>
    [AvaloniaTheory]
    [InlineData(Hand.Mouse, 1280, 800)]
    [InlineData(Hand.Touch, 844, 390)]
    [InlineData(Hand.Gamepad, 1280, 800)]
    [InlineData(Hand.Keyboard, 844, 390)]
    public void A8_and_U2_the_full_battle_by_one_device_alone_gives_the_expected_log(Hand hand, int width, int height)
    {
        using var screen = new Screen(hand, width, height);
        screen.Begin(Full);
        foreach (var action in Full.Actions) screen.Act(action);
        Assert.Contains("VICTORY", screen.Text);
        screen.Capture($"won-by-{hand}");
        Assert.Equal(Expected(Full), screen.SaveLog());
    }

    [AvaloniaFact]
    public void U2_devices_can_be_switched_at_every_action()
    {
        using var screen = new Screen();
        screen.Begin(Full);
        Hand[] hands = [Hand.Touch, Hand.Gamepad, Hand.Mouse, Hand.Keyboard];
        foreach (var (i, action) in Full.Actions.Index())
        {
            screen.Hand = hands[i % hands.Length];
            screen.Act(action);
        }
        Assert.Equal(Expected(Full), screen.SaveLog());
    }

    [AvaloniaFact]
    public void U2_devices_can_be_switched_in_the_middle_of_one_action()
    {
        using var screen = new Screen(Hand.Touch);
        screen.Begin(1);
        screen.Choose(new Tile(1, 6));
        screen.Hand = Hand.Gamepad;
        screen.Choose(new Tile(3, 4));
        Assert.Contains("A choose", screen.Text);
        screen.Hand = Hand.Mouse;
        screen.Press("Attack Lancer");
        Assert.DoesNotContain("A choose", screen.Text);
        screen.Hand = Hand.Keyboard;
        screen.Send(Command.Back);
        Assert.Equal(PlayStep.PickAction, screen.Session.Step);
        screen.Hand = Hand.Gamepad;
        screen.Press("Attack Lancer");
        screen.Hand = Hand.Touch;
        screen.Press("Attack");
        Assert.Equal(PlayStep.Watching, screen.Session.Step);
        Assert.IsType<ActionCommitted>(screen.Session.Battle.Events[2]);
    }

    /// <summary>
    /// A7 for the player app: every shared script a person could play, since the menus never offer an illegal action.
    /// PROMETHEUS_APP_LOGS keeps the saved logs, and check.py compares those with the shared answers.
    /// </summary>
    [AvaloniaFact]
    public void A7_every_legal_script_played_in_the_app_gives_the_runners_log()
    {
        var folder = Environment.GetEnvironmentVariable("PROMETHEUS_APP_LOGS");
        var played = 0;
        foreach (var script in Screen.Scripts)
        {
            var expected = script.Play(Reference);
            if (expected.Rejected.Count > 0) continue;
            using var screen = new Screen(Hand.Touch, 844, 390);
            screen.Begin(script);
            foreach (var action in script.Actions) screen.Act(action);
            var log = screen.SaveLog();
            Assert.Equal(Json.Write(expected), log);
            played++;
            if (string.IsNullOrEmpty(folder)) continue;
            Directory.CreateDirectory(folder);
            File.WriteAllText(Path.Combine(folder, script.Id + ".json"), log);
        }
        Assert.Equal(16, played);
    }

    [AvaloniaFact]
    public void L1_changing_skin_during_a_battle_changes_looks_and_not_the_log()
    {
        using var screen = new Screen(Hand.Gamepad);
        screen.Begin(Full);
        string[] names = ["alternate", "missing-image", "default"];
        foreach (var (i, action) in Full.Actions.Index())
        {
            var name = names[i % names.Length];
            screen.OpenMenu();
            screen.Press("Skin:");
            Assert.Contains($"Skin: {name}", screen.Labels);
            Assert.Equal(name == "missing-image", screen.Text.Contains("units/does_not_exist.png could not be loaded"));
            screen.Send(Command.Back);
            if (i < names.Length) screen.Capture($"skin-{name}");
            screen.Act(action);
        }
        Assert.Equal(Expected(Full), screen.SaveLog());
    }

    [AvaloniaFact]
    public void A1_seize_is_offered_on_the_free_objective_and_wins()
    {
        using var screen = new Screen();
        screen.Begin(Screen.Script("A1_seize_wins"));
        screen.Choose(new Tile(5, 1));
        Assert.DoesNotContain("Seize", screen.Labels);
        screen.Choose(new Tile(6, 1));
        Assert.Contains("Seize", screen.Labels);
        screen.Press("Seize");
        screen.SkipEvents();
        Assert.Contains("VICTORY", screen.Text);
        Assert.Contains("the objective was seized", screen.Text);
    }

    [AvaloniaFact]
    public void A2_standing_there_does_not_win_and_blade_is_not_offered_seize()
    {
        using (var screen = new Screen())
        {
            screen.Begin(Screen.Script("A2_standing_does_not_win"));
            screen.Choose(new Tile(5, 1));
            screen.Choose(new Tile(6, 1));
            screen.Press("Wait");
            Assert.Equal(PlayStep.PickUnit, screen.Session.Step);
        }
        using var other = new Screen();
        other.Begin(Screen.Script("A2_ineligible_rejected"));
        other.Choose(new Tile(5, 1));
        other.Choose(new Tile(6, 1));
        Assert.Equal(["Wait", "Cancel move"], other.Labels);
    }

    [AvaloniaTheory]
    [InlineData("A3_protected_unit_falls", "a protected unit fell")]
    [InlineData("A4_turn_limit", "the turn limit passed")]
    public void A3_and_A4_are_shown_as_defeats(string id, string reason)
    {
        using var screen = new Screen();
        screen.Begin(Screen.Script(id));
        Assert.Equal(PlayStep.PickUnit, screen.Session.Step); // Play goes on until the turn ends.
        screen.EndTurn();
        screen.SkipEvents();
        Assert.Contains("DEFEAT", screen.Text);
        Assert.Contains(reason, screen.Text);
        Assert.Contains("Play again", screen.Labels);
    }

    [AvaloniaFact]
    public void A5_with_every_enemy_gone_the_battle_goes_on()
    {
        using var screen = new Screen();
        var script = Screen.Script("A5_no_automatic_rout");
        screen.Begin(script);
        foreach (var action in script.Actions) screen.Act(action);
        Assert.Equal(PlayStep.PickUnit, screen.Session.Step);
        Assert.Contains("Turn 2: your turn", screen.Text);
        Assert.DoesNotContain(screen.Session.Battle.Units, u => u.Alliance == "foes");
    }

    /// <summary>The enemy phase is shown one event at a time, at its own pace, and nothing is shown before it happens.</summary>
    [AvaloniaFact]
    public async Task A6_an_idle_player_sees_the_lancer_move_and_attack_blade()
    {
        using var screen = new Screen();
        screen.Begin(1);
        screen.EndTurn();
        var replay = screen.Session.Replay;
        Assert.Contains("Turn 1: enemy turn", screen.Text);
        Assert.Equal((new Tile(4, 4), 20), (replay.Units[3].Tile, replay.Units[1].Hp));

        var waited = Stopwatch.StartNew();
        while (replay.Current is not ActionCommitted)
        {
            Assert.True(waited.Elapsed < TimeSpan.FromSeconds(5), "The enemy phase does not go on by itself.");
            await Task.Delay(10, TestContext.Current.CancellationToken);
            Screen.Settle();
        }
        Assert.True(waited.ElapsedMilliseconds > 700);
        Assert.Contains("Lancer moves (4,4) to (1,5) and attacks Blade", screen.Text);
        Assert.Equal((new Tile(4, 4), new Tile(1, 5)), (replay.Path[0], replay.Path[^1]));

        screen.Press("Next");
        var strike = Assert.IsType<StrikeMade>(replay.Current);
        Assert.Equal(strike.Hit ? $"-{strike.Damage}" : "MISS", screen.Board.Scene!.Popup!.Text);
        Assert.Equal(strike.HpLeft, replay.Units[1].Hp);
    }
}
