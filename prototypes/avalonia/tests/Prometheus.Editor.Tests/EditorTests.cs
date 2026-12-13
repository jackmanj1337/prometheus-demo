using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.Input;
using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Editor.Tests;

/// <summary>The acceptance checks E1 to E4, through the window.</summary>
public sealed class EditorTests
{
    private static Unit UnitIn(Screen screen, string id) => screen.Copy.Pack.Units.Single(u => u.Id == id);

    /// <summary>Make an edit, then check that undo and redo each restore exactly what they should.</summary>
    private static void UndoneAndRedone(Screen screen, Action edit)
    {
        var before = Json.Write(screen.Copy.Pack);
        edit();
        var after = Json.Write(screen.Copy.Pack);
        Assert.NotEqual(before, after);
        screen.Click("Undo");
        Assert.Equal(before, Json.Write(screen.Copy.Pack));
        screen.Click("Redo");
        Assert.Equal(after, Json.Write(screen.Copy.Pack));
    }

    [AvaloniaFact]
    public void E1_paint_place_move_edit_and_objective_each_undo_and_redo()
    {
        using var screen = new Screen();
        screen.Capture("editor-start");

        UndoneAndRedone(screen, () =>
        {
            screen.PickTool("forest");
            screen.Drag((0, 0), (4, 0)); // One quick stroke that skips the tiles between.
        });
        Assert.Equal("FFFFF...", screen.Copy.Pack.Grid[0]);

        UndoneAndRedone(screen, () =>
        {
            screen.PickTool("Select and move");
            screen.Drag((1, 6), (3, 7));
        });
        Assert.Equal(new Tile(3, 7), UnitIn(screen, "blade").Tile);

        UndoneAndRedone(screen, () =>
        {
            screen.PickTool("Add unit");
            screen.ClickTile(4, 6);
        });
        Assert.Equal(new Tile(4, 6), UnitIn(screen, "blade_2").Tile);

        UndoneAndRedone(screen, () =>
        {
            screen.ClickTile(0, 7);
            screen.Type("HP", "25");
        });
        Assert.Equal(25, UnitIn(screen, "mage").Hp);

        UndoneAndRedone(screen, () =>
        {
            screen.PickTool("Place objective");
            screen.ClickTile(7, 0);
        });
        Assert.Equal([new Tile(7, 0)], BoardScene.ObjectivesOf(screen.Copy.Pack));
        screen.Capture("editor-edited");
    }

    [AvaloniaFact]
    public void Other_ways_to_edit_a_unit_work()
    {
        using var screen = new Screen();
        screen.ClickTile(0, 7);
        UndoneAndRedone(screen, () => screen.Choose("Weapon", "bow"));
        UndoneAndRedone(screen, () => screen.Choose("Faction", "enemy"));
        UndoneAndRedone(screen, () => screen.Choose("Sprite", "archer"));
        UndoneAndRedone(screen, () => screen.Type("Name", "Wizard é"));
        UndoneAndRedone(screen, () => screen.Type("Column", "2"));
        UndoneAndRedone(screen, () => screen.Click(screen.Find<CheckBox>("Can seize")));
        UndoneAndRedone(screen, () =>
        {
            screen.Click("Move unit on map");
            screen.ClickTile(5, 7);
        });
        UndoneAndRedone(screen, () => screen.Choose("This unit falls", "mage"));
        UndoneAndRedone(screen, () => screen.Type("This turn is over", "12"));
        var mage = UnitIn(screen, "mage");
        Assert.Equal(("bow", "enemy", "archer", "Wizard é", new Tile(5, 7), true),
            (mage.Weapon, mage.Faction, mage.Sprite, mage.Name, mage.Tile, mage.CanSeize));
        UndoneAndRedone(screen, () => screen.Click("Delete unit"));
        Assert.Contains("The protected unit is not in this pack", screen.Text);
    }

    [AvaloniaFact]
    public void Typing_in_a_field_is_one_step_and_the_keyboard_undoes_it()
    {
        using var screen = new Screen();
        screen.ClickTile(0, 6);
        var before = Json.Write(screen.Copy.Pack);
        screen.Type("HP", "123");
        Assert.Equal(123, UnitIn(screen, "captain").Hp);
        screen.Press(Key.Z, RawInputModifiers.Control); // While the box still has the focus.
        Assert.Equal(before, Json.Write(screen.Copy.Pack));
        Assert.Equal("20", screen.Find<TextBox>("HP").Text);
        screen.Press(Key.Y, RawInputModifiers.Control);
        Assert.Equal("123", screen.Find<TextBox>("HP").Text);
    }

    [AvaloniaTheory]
    [InlineData("")]
    [InlineData("6.5")]
    [InlineData("-3")]
    [InlineData("1000")]
    public void A_number_that_is_not_allowed_is_explained_and_never_kept(string text)
    {
        using var screen = new Screen();
        screen.ClickTile(0, 6);
        screen.Type("STR", text);
        Assert.Contains("Whole number, 0 to 999", screen.Text);
        screen.ClickTile(0, 6);
        Assert.DoesNotContain("Whole number", screen.Text);
        var shown = int.Parse(screen.Find<TextBox>("STR").Text!);
        Assert.Equal(shown, UnitIn(screen, "captain").Str);
        Assert.InRange(shown, 0, 999);
    }

    [AvaloniaFact]
    public void Leaving_a_field_by_removing_its_unit_or_pack_is_safe()
    {
        using var screen = new Screen();
        screen.ClickTile(0, 7);
        screen.Type("HP", "9");
        Assert.True(screen.Window.OpenPack(Screen.Shared("broken-packs", "missing_objective.json")));
        Screen.Settle();
        screen.Type("This turn is over", "5");
        screen.ClickTile(0, 7);
        screen.Type("HP", "9");
        screen.Copy.Undo();
        screen.Copy.Edit("Remove", screen.Copy.Pack.RemoveUnit("mage"));
        Screen.Settle();
        Assert.Contains("Select a unit to edit it", screen.Text);
    }

    [AvaloniaFact]
    public void E2_a_battle_changes_nothing_that_is_saved()
    {
        using var screen = new Screen();
        screen.ClickTile(0, 6);
        screen.Type("HP", "30");
        screen.NextFile = screen.Temp("before.json");
        screen.Click("Save as…");

        screen.Click("Play");
        screen.SkipEvents();
        Assert.Equal(30, screen.Board.Scene!.Units[0].Hp);
        screen.ClickTile(1, 6);
        screen.ClickTile(1, 5);
        screen.Capture("preview-move");
        screen.Click("Wait");
        screen.EndTurn();
        screen.Capture("preview-after-enemy");
        Assert.Contains("attacks", screen.Text);
        screen.Click("Reset battle");
        screen.SkipEvents();
        Assert.DoesNotContain("attacks", screen.Text);
        screen.EndTurn();
        screen.Click("Return to editor");

        screen.NextFile = screen.Temp("after.json");
        screen.Click("Save as…");
        Assert.Equal(File.ReadAllBytes(screen.Temp("before.json")), File.ReadAllBytes(screen.Temp("after.json")));
        Assert.Contains("\"hp\": 30", File.ReadAllText(screen.Temp("after.json")));
        Assert.Equal("HP of Captain", screen.Copy.UndoName); // The history survives a battle too.
    }

    [AvaloniaFact]
    public void E3_save_close_and_reopen_keeps_the_meaning()
    {
        using var first = new Screen();
        first.PickTool("wall");
        first.ClickTile(7, 7);
        first.NextFile = first.Temp("mine.json");
        first.Click("Save");
        var saved = Json.Write(first.Copy.Pack);
        first.Window.Close();
        Screen.Settle();
        Assert.False(first.Window.IsVisible);

        using var second = new Screen { NextFile = first.Temp("mine.json") };
        second.Click("Open…");
        Assert.Equal(saved, Json.Write(second.Copy.Pack));
        Assert.Contains("mine.json", second.Text);
        second.PickTool("plain");
        second.ClickTile(7, 7);
        second.Press(Key.S, RawInputModifiers.Control);
        Assert.Contains("........\"\n  ]", File.ReadAllText(first.Temp("mine.json")));
    }

    [AvaloniaFact]
    public void Unsaved_changes_are_not_lost_by_closing_or_opening()
    {
        using var screen = new Screen();
        screen.PickTool("wall");
        screen.ClickTile(7, 7);
        screen.Window.Close();
        Screen.Settle();
        Assert.True(screen.Window.IsVisible);
        screen.Capture("editor-unsaved");
        screen.Click("Cancel");
        Assert.True(screen.Window.IsVisible);

        screen.NextFile = null; // Choosing Save and then cancelling the dialog keeps everything too.
        screen.Click("Open…");
        screen.Click("Save");
        Assert.True(screen.Copy.HasUnsavedChanges);

        screen.Window.Close();
        Screen.Settle();
        screen.Click("Discard changes");
        Assert.False(screen.Window.IsVisible);
    }

    public static TheoryData<string> Refused => new(
        "duplicate_id", "missing_field", "uneven_grid", "unknown_field", "unknown_reference", "unknown_version", "wrong_type");

    [AvaloniaTheory]
    [MemberData(nameof(Refused))]
    public void E4_a_pack_that_cannot_open_keeps_the_one_already_open(string name)
    {
        using var screen = new Screen();
        screen.PickTool("wall");
        screen.ClickTile(7, 7);
        var before = Json.Write(screen.Copy.Pack);
        Assert.False(screen.Window.OpenPack(Screen.Shared("broken-packs", name + ".json")));
        Screen.Settle();
        Assert.Equal(before, Json.Write(screen.Copy.Pack));
        Assert.Contains($"{name}.json cannot open", screen.Text);
        if (name == "wrong_type") screen.Capture("editor-refused");
    }

    [AvaloniaTheory]
    [InlineData("missing_objective")]
    [InlineData("no_eligible_unit")]
    [InlineData("invalid_objective_tile")]
    [InlineData("missing_protected_unit")]
    [InlineData("unit_outside_map")]
    [InlineData("unit_on_wall")]
    [InlineData("overlapping_units")]
    public void E4_a_problem_is_shown_where_it_is_fixed_and_blocks_play_until_then(string name)
    {
        using var screen = new Screen();
        Assert.True(screen.Window.OpenPack(Screen.Shared("broken-packs", name + ".json")));
        Screen.Settle();
        var problem = Assert.Single(screen.Copy.Problems);
        var explanation = problem.Explain();

        // It cannot be played by button or key, but it can be saved.
        Assert.False(screen.Find<Button>("Play").IsEffectivelyEnabled);
        screen.Press(Key.F5);
        Assert.Contains("Fix 1 problem to play", screen.Text);
        screen.NextFile = screen.Temp("still-broken.json");
        screen.Click("Save as…");
        Assert.Equal([problem], PackFile.Open(File.ReadAllText(screen.NextFile)).Problems);

        // Following the problem leads to a second copy of the message, beside the control that fixes it.
        screen.Click(screen.All<Button>().Single(b => b.Tag is Problem));
        Assert.Equal(2, screen.All<TextBlock>().Count(t => t.Text?.Contains(explanation) == true));
        screen.Capture("problem-" + name);

        switch (name)
        {
            case "missing_objective":
                screen.Click("Add a Seize objective");
                screen.ClickTile(6, 1);
                break;
            case "no_eligible_unit":
                screen.ClickTile(0, 6);
                screen.Click(screen.Find<CheckBox>("Can seize"));
                break;
            case "invalid_objective_tile":
                screen.Click("Move objective on map");
                screen.ClickTile(6, 1);
                break;
            case "missing_protected_unit":
                screen.Choose("This unit falls", "captain");
                break;
            case "unit_outside_map":
                screen.Click("Move unit on map");
                screen.ClickTile(0, 7);
                break;
            default:
                // Both leave the unit selected, so it can be dragged even from under another.
                var tile = screen.Copy.Pack.Units.Single(u => u.Id == screen.All<EditorView>().Single().SelectedUnit).Tile;
                screen.Drag((tile.Column, tile.Row), (3, 7));
                break;
        }
        Assert.Empty(screen.Copy.Problems);
        Assert.DoesNotContain(explanation, screen.Text);
        screen.Click("Play");
        Assert.NotEmpty(screen.All<PreviewView>());
    }

    [AvaloniaFact]
    public void Several_problems_are_all_listed()
    {
        using var screen = new Screen();
        screen.PickTool("wall");
        screen.ClickTile(6, 1); // Under the objective and the Keep Guard at once.
        screen.PickTool("Select and move");
        screen.Drag((1, 6), (0, 6));
        Assert.Contains("Fix 3 problems to play", screen.Text);
        screen.Capture("problem-several");
    }

    [AvaloniaFact]
    public void Clicking_overlapping_units_goes_round_them()
    {
        using var screen = new Screen();
        var editor = screen.All<EditorView>().Single();
        screen.Drag((1, 6), (0, 6));
        Assert.Equal("blade", editor.SelectedUnit);
        screen.ClickTile(0, 6);
        Assert.Equal("captain", editor.SelectedUnit);
        screen.ClickTile(0, 6);
        Assert.Equal("blade", editor.SelectedUnit);
        screen.ClickTile(5, 5);
        Assert.Null(editor.SelectedUnit);
    }

    [AvaloniaFact]
    public void Escape_and_releasing_off_the_map_abandon_a_move()
    {
        using var screen = new Screen();
        screen.Click(screen.All<ListBoxItem>().First());
        Assert.Equal("captain", screen.All<EditorView>().Single().SelectedUnit);
        screen.Click("Move unit on map");
        screen.Press(Key.Escape);
        screen.ClickTile(3, 5);
        screen.Drag((0, 6), (-3, 6));
        Assert.False(screen.Copy.HasUnsavedChanges);
    }
}
