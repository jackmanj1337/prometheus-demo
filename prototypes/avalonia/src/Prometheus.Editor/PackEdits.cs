using Prometheus.Simulation;

namespace Prometheus.Editor;

/// <summary>Edits to a pack. Each returns a changed copy and may leave problems for validation to report.</summary>
public static class PackEdits
{
    public static Pack Paint(this Pack pack, Tile tile, string symbol)
    {
        var row = pack.Grid[tile.Row];
        return pack with { Grid = Replace(pack.Grid, tile.Row, row[..tile.Column] + symbol + row[(tile.Column + 1)..]) };
    }

    public static Pack ChangeUnit(this Pack pack, string id, Func<Unit, Unit> change) =>
        pack with { Units = pack.Units.Select(u => u.Id == id ? change(u) : u).ToList() };

    public static Pack RemoveUnit(this Pack pack, string id) =>
        pack with { Units = pack.Units.Where(u => u.Id != id).ToList() };

    /// <summary>Whether a new unit can be made: it needs a faction and a weapon.</summary>
    public static bool CanAddUnit(this Pack pack) => pack.Factions.Count > 0 && pack.Weapons.Count > 0;

    /// <summary>Add a copy of a unit, or a plain one when there is nothing to copy. It acts last.</summary>
    public static (Pack Pack, string Id) AddUnit(this Pack pack, Unit? like, Tile tile)
    {
        like ??= new Unit(
            "unit", "unit", "Unit", pack.Factions[0].Id, tile,
            Hp: 20, Str: 5, Mag: 0, Def: 3, Res: 1, Skl: 5, Spd: 5, Luk: 1, Mov: 4, pack.Weapons.Keys.First(), CanSeize: false);
        var id = like.Id;
        for (var n = 2; pack.Units.Any(u => u.Id == id); n++) id = $"{like.Id}_{n}";
        return (pack with { Units = [.. pack.Units, like with { Id = id, Tile = tile }] }, id);
    }

    public static Pack SetVictory(this Pack pack, string alliance, int index, VictoryRule rule) =>
        pack.ChangeObjectives(alliance, o => o with { Victory = Replace(o.Victory, index, rule) });

    public static Pack AddVictory(this Pack pack, string alliance, VictoryRule rule) =>
        pack.ChangeObjectives(alliance, o => o with { Victory = [.. o.Victory, rule] });

    public static Pack SetDefeat(this Pack pack, string alliance, int index, DefeatRule rule) =>
        pack.ChangeObjectives(alliance, o => o with { Defeat = Replace(o.Defeat, index, rule) });

    private static Pack ChangeObjectives(this Pack pack, string alliance, Func<Objectives, Objectives> change)
    {
        var objectives = new Dictionary<string, Objectives>(pack.Objectives);
        objectives[alliance] = change(objectives.GetValueOrDefault(alliance) ?? new Objectives([], []));
        return pack with { Objectives = objectives };
    }

    private static List<T> Replace<T>(IReadOnlyList<T> list, int index, T value)
    {
        var copy = list.ToList();
        copy[index] = value;
        return copy;
    }
}
