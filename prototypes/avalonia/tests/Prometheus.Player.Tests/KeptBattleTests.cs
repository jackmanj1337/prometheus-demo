using Avalonia.Headless.XUnit;
using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Player.Tests;

/// <summary>U5: closing the app and going on with the battle later.</summary>
public sealed class KeptBattleTests
{
    private static readonly Pack Reference = SuppliedContent.ReferencePack();

    /// <summary>Close and reopen the app before every action, even while the enemy phase is still being shown.</summary>
    [AvaloniaTheory]
    [InlineData("FULL_win_from_start")]
    [InlineData("A5_no_automatic_rout")] // Begins from a prepared state.
    public void A_battle_continued_after_every_action_gives_the_same_log(string id)
    {
        var (script, kept) = (Screen.Script(id), new Kept());
        for (var i = 0; i <= script.Actions.Count; i++)
        {
            using var screen = new Screen(Hand.Touch, 844, 390, kept: kept);
            screen.NothingIsCutOff();
            if (i == 0) screen.Begin(script);
            else
            {
                screen.Press("Continue battle");
                Assert.NotEqual(PlayStep.Watching, screen.Session.Step);
            }
            if (i < script.Actions.Count) screen.Act(script.Actions[i]);
            else Assert.Equal(Json.Write(script.Play(Reference)), screen.SaveLog());
        }
    }

    [AvaloniaFact]
    public void Only_a_committed_action_replaces_the_kept_battle()
    {
        var kept = new Kept();
        using var screen = new Screen(kept: kept);
        Assert.DoesNotContain("Continue battle", screen.Labels);
        screen.Begin(1);
        screen.Choose(new Tile(1, 6));
        Assert.Null(kept.Text);
        screen.Choose(new Tile(1, 6));
        screen.Press("Wait");
        Assert.Single(Json.ReadKeptBattle(kept.Text!).Actions);
    }

    [AvaloniaTheory]
    [InlineData("not a battle")]
    [InlineData("{}")]
    public void An_unreadable_kept_battle_is_not_offered(string text)
    {
        using var screen = new Screen(kept: new Kept { Text = text });
        Assert.DoesNotContain("Continue battle", screen.Labels);
        screen.Begin(1);
        Assert.Equal(PlayStep.PickUnit, screen.Session.Step);
    }

    [AvaloniaFact]
    public void A_battle_that_cannot_be_kept_says_so_and_goes_on()
    {
        using var screen = new Screen(kept: new Kept { Full = true });
        screen.Begin(1);
        screen.Choose(new Tile(1, 6));
        screen.Choose(new Tile(1, 6));
        screen.Press("Wait");
        Assert.Contains("could not be kept for later", screen.Text);
        Assert.Equal(PlayStep.PickUnit, screen.Session.Step);
    }
}
