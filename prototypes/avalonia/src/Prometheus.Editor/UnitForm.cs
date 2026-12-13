using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Prometheus.Simulation;

namespace Prometheus.Editor;

/// <summary>The properties of one unit.</summary>
internal sealed class UnitForm : StackPanel
{
    private const int Most = 999;

    /// <summary>Every whole-number property. Adding a line here adds it to the editor.</summary>
    private static readonly (string Label, int Least, Func<Unit, int> Get, Func<Unit, int, Unit> Set)[] Numbers =
    [
        ("HP", 1, u => u.Hp, (u, v) => u with { Hp = v }),
        ("STR", 0, u => u.Str, (u, v) => u with { Str = v }),
        ("MAG", 0, u => u.Mag, (u, v) => u with { Mag = v }),
        ("DEF", 0, u => u.Def, (u, v) => u with { Def = v }),
        ("RES", 0, u => u.Res, (u, v) => u with { Res = v }),
        ("SKL", 0, u => u.Skl, (u, v) => u with { Skl = v }),
        ("SPD", 0, u => u.Spd, (u, v) => u with { Spd = v }),
        ("LUK", 0, u => u.Luk, (u, v) => u with { Luk = v }),
        ("MOV", 0, u => u.Mov, (u, v) => u with { Mov = v }),
    ];

    private readonly WorkingCopy _copy;
    private readonly string _id;
    private readonly List<(Field Field, string? Name)> _fields = [];

    public UnitForm(WorkingCopy copy, string id, Func<IEnumerable<string>> sprites)
    {
        _copy = copy;
        _id = id;
        MapSize = (copy.Pack.Grid[0].Length, copy.Pack.Grid.Count);

        Children.Add(new TextBlock { Text = $"ID: {id}", FontSize = 12, Opacity = 0.8, Margin = new(0, 0, 0, 6) });
        var who = NewGrid(2);
        Add(who, "name", Field.Text("Name", () => Unit.Name, v => Set("Name", u => u with { Name = v }), copy.EndStroke));
        Add(who, "sprite", Field.Choice("Sprite", sprites, () => Unit.Sprite, v => Set("Sprite", u => u with { Sprite = v })));
        Add(who, "faction", Field.Choice("Faction", () => copy.Pack.Factions.Select(f => f.Id), () => Unit.Faction,
            v => Set("Faction", u => u with { Faction = v })));
        Add(who, "weapon", Field.Choice("Weapon", () => copy.Pack.Weapons.Keys, () => Unit.Weapon,
            v => Set("Weapon", u => u with { Weapon = v })));

        var place = NewGrid(2);
        Add(place, "tile", Field.Number("Column", 0, MapSize.Columns - 1, () => Unit.Tile.Column,
            v => Set("Column", u => u with { Tile = u.Tile with { Column = v } }), copy.EndStroke));
        Add(place, null, Field.Number("Row", 0, MapSize.Rows - 1, () => Unit.Tile.Row,
            v => Set("Row", u => u with { Tile = u.Tile with { Row = v } }), copy.EndStroke));

        var numbers = NewGrid(3);
        foreach (var (label, least, get, set) in Numbers)
            Add(numbers, label.ToLowerInvariant(), Field.Number(
                label, least, Most, () => get(Unit), v => Set(label, u => set(u, v)), copy.EndStroke));

        Add(this, "can_seize", Field.Tick("Can seize", () => Unit.CanSeize, v => Set("Can seize", u => u with { CanSeize = v })));
    }

    public string Id => _id;

    /// <summary>The map the column and row limits were made for.</summary>
    public (int Columns, int Rows) MapSize { get; }

    private Unit Unit => _copy.Pack.Units.Single(u => u.Id == _id);

    public void Refresh()
    {
        var index = _copy.Pack.Units.Index().Single(u => u.Item.Id == _id).Index;
        foreach (var (field, name) in _fields)
            field.Refresh(name is null ? [] : _copy.Problems.Where(p => p.At == Problem.Path("units", index, name)));
    }

    private void Set(string label, Func<Unit, Unit> change) =>
        _copy.Edit($"{label} of {Unit.Name}", _copy.Pack.ChangeUnit(_id, change), $"{_id}/{label}");

    private UniformGrid NewGrid(int columns)
    {
        var grid = new UniformGrid { Columns = columns };
        Children.Add(grid);
        return grid;
    }

    private void Add(Panel panel, string? name, Field field)
    {
        panel.Children.Add(field);
        _fields.Add((field, name));
    }
}
