using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Editor.Tests;

/// <summary>Editing, history and files without an interface.</summary>
public sealed class WorkingCopyTests : IDisposable
{
    private readonly string _folder = Directory.CreateTempSubdirectory("prometheus-copy-").FullName;
    private readonly WorkingCopy _copy = new(SuppliedContent.ReferencePack());

    public void Dispose() => Directory.Delete(_folder, recursive: true);

    private string Temp(string name) => Path.Combine(_folder, name);

    public static TheoryData<string> Edits => new("paint", "add", "move", "delete", "property", "objective", "protect", "turns");

    private static Pack Apply(string edit, Pack pack) => edit switch
    {
        "paint" => pack.Paint(new Tile(7, 7), "#"),
        "add" => pack.AddUnit(pack.Units[3], new Tile(5, 5)).Pack,
        "move" => pack.ChangeUnit("mage", u => u with { Tile = new Tile(3, 3) }),
        "delete" => pack.RemoveUnit("archer"),
        "property" => pack.ChangeUnit("blade", u => u with { Hp = 33, CanSeize = true }),
        "objective" => pack.SetVictory("allies", 0, new SeizeRule(new Tile(0, 0))),
        "protect" => pack.SetDefeat("allies", 0, new ProtectRule("mage")),
        "turns" => pack.SetDefeat("allies", 1, new TurnLimitRule(12)),
        _ => throw new ArgumentException(edit),
    };

    [Theory]
    [MemberData(nameof(Edits))]
    public void Every_edit_can_be_undone_redone_saved_and_reopened(string edit)
    {
        var before = Json.Write(_copy.Pack);
        var after = Json.Write(Apply(edit, _copy.Pack));
        Assert.NotEqual(before, after);

        _copy.Edit(edit, Apply(edit, _copy.Pack));
        Assert.True(_copy.HasUnsavedChanges);
        _copy.Undo();
        Assert.Equal(before, Json.Write(_copy.Pack));
        Assert.False(_copy.HasUnsavedChanges);
        _copy.Redo();
        Assert.Equal(after, Json.Write(_copy.Pack));

        _copy.Save(Temp("pack.json"));
        Assert.False(_copy.HasUnsavedChanges);
        var reopened = new WorkingCopy(SuppliedContent.ReferencePack());
        Assert.NotNull(reopened.Open(Temp("pack.json")).Pack);
        Assert.Equal(after, Json.Write(reopened.Pack));
        Assert.Null(reopened.UndoName);
    }

    [Fact]
    public void A_new_edit_forgets_what_was_undone()
    {
        _copy.Edit("one", Apply("paint", _copy.Pack));
        _copy.Edit("two", Apply("move", _copy.Pack));
        _copy.Undo();
        _copy.Edit("three", Apply("property", _copy.Pack));
        Assert.Null(_copy.RedoName);
        _copy.Undo();
        Assert.Equal("one", _copy.UndoName);
    }

    [Fact]
    public void A_stroke_is_one_step_until_it_ends()
    {
        var before = Json.Write(_copy.Pack);
        for (var column = 0; column < 4; column++) _copy.Edit("Paint", _copy.Pack.Paint(new Tile(column, 0), "F"), "paint");
        _copy.EndStroke();
        _copy.Edit("Paint", _copy.Pack.Paint(new Tile(7, 0), "F"), "paint");
        _copy.Undo();
        Assert.Equal("FFFF....", _copy.Pack.Grid[0]);
        _copy.Undo();
        Assert.Equal(before, Json.Write(_copy.Pack));
        Assert.Null(_copy.UndoName);
    }

    [Fact]
    public void An_edit_that_changes_nothing_is_not_a_step()
    {
        _copy.Edit("Paint", _copy.Pack.Paint(new Tile(0, 0), "."));
        Assert.Null(_copy.UndoName);
        _copy.Edit("HP", _copy.Pack.ChangeUnit("mage", u => u with { Hp = 1 }), "hp");
        _copy.Edit("HP", _copy.Pack.ChangeUnit("mage", u => u with { Hp = 16 }), "hp");
        Assert.Null(_copy.UndoName);
    }

    [Theory]
    [InlineData("unknown_field.json")]
    [InlineData("unknown_version.json")]
    public void A_refused_file_leaves_the_pack_history_and_file_alone(string name)
    {
        _copy.Save(Temp("mine.json"));
        _copy.Edit("one", Apply("paint", _copy.Pack));
        var before = Json.Write(_copy.Pack);
        Assert.Null(_copy.Open(Screen.Shared("broken-packs", name)).Pack);
        Assert.Equal(before, Json.Write(_copy.Pack));
        Assert.Equal("one", _copy.UndoName);
        Assert.Equal(Temp("mine.json"), _copy.SavedAs);
        Assert.True(_copy.HasUnsavedChanges);
    }

    [Fact]
    public void Damaged_text_is_refused_rather_than_repaired()
    {
        var bytes = File.ReadAllBytes(Screen.Shared("reference-battle.json"));
        bytes[Array.IndexOf(bytes, (byte)'R')] = 0xFF;
        File.WriteAllBytes(Temp("damaged.json"), bytes);
        Assert.Throws<System.Text.DecoderFallbackException>(() => _copy.Open(Temp("damaged.json")));
        Assert.False(_copy.HasUnsavedChanges);
    }

    [Fact]
    public void A_failed_save_keeps_the_old_file_and_the_unsaved_changes()
    {
        var file = Temp("pack.json");
        _copy.Save(file);
        var old = File.ReadAllText(file);
        _copy.Edit("one", Apply("paint", _copy.Pack));
        Directory.CreateDirectory(file + ".part"); // Stands in the way of the temporary file.
        Assert.ThrowsAny<Exception>(() => _copy.Save(file));
        Assert.Equal(old, File.ReadAllText(file));
        Assert.True(_copy.HasUnsavedChanges);
    }

    [Fact]
    public void New_units_get_ids_of_their_own()
    {
        var (one, first) = _copy.Pack.AddUnit(_copy.Pack.Units[3], new Tile(5, 5));
        var (two, second) = one.AddUnit(one.Units[3], new Tile(5, 6));
        Assert.Equal(("lancer_2", "lancer_3"), (first, second));
        Assert.Equal(two.Units.Count, two.Units.Select(u => u.Id).Distinct().Count());
        var empty = _copy.Pack with { Units = [] };
        Assert.NotNull(PackFile.Open(Json.Write(empty.AddUnit(null, new Tile(0, 0)).Pack)).Pack);
    }
}
