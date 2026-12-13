namespace Prometheus.Simulation.Tests;

/// <summary>The frozen inputs, and small changes to them for single rules. Never opens the expected logs.</summary>
internal static class Shared
{
    public static string Folder { get; } = FindFolder();
    public static string PackFile => Path.Combine(Folder, "reference-battle.json");
    public static string ScriptsFile => Path.Combine(Folder, "action-scripts.json");
    public static Pack Reference { get; } = Simulation.PackFile.Open(File.ReadAllText(PackFile)).Pack!;

    public static Unit Unit(string id) => Reference.Units.Single(u => u.Id == id);

    /// <summary>Change one unit in a copy of a pack.</summary>
    public static Pack With(this Pack pack, string id, Func<Unit, Unit> change) =>
        pack with { Units = pack.Units.Select(u => u.Id == id ? change(u) : u).ToList() };

    /// <summary>Replace the map with plain, forest and wall symbols.</summary>
    public static Pack WithGrid(this Pack pack, params string[] rows) => pack with { Grid = rows };

    /// <summary>Keep only the named units, in the order given, at the given tiles.</summary>
    public static Pack Placing(this Pack pack, params (string Id, int Column, int Row)[] places) => pack with
    {
        Units = places.Select(p => pack.Units.Single(u => u.Id == p.Id) with { Tile = new Tile(p.Column, p.Row) }).ToList(),
    };

    public static Pack WithObjectives(this Pack pack, IReadOnlyList<VictoryRule> victory, params DefeatRule[] defeat) =>
        pack with { Objectives = new Dictionary<string, Objectives> { ["allies"] = new(victory, defeat) } };

    public static Pack WithoutObjectives(this Pack pack) => pack.WithObjectives([]);

    public static readonly BattleAction EndPhase = new(ActionKind.EndPhase);

    public static BattleAction Wait(string unit, int column, int row) =>
        new(ActionKind.Wait, unit, new Tile(column, row));

    public static BattleAction Attack(string unit, int column, int row, string target) =>
        new(ActionKind.Attack, unit, new Tile(column, row), target);

    public static BattleAction Seize(string unit, int column, int row) =>
        new(ActionKind.Seize, unit, new Tile(column, row));

    private static string FindFolder()
    {
        for (var folder = new DirectoryInfo(AppContext.BaseDirectory); folder is not null; folder = folder.Parent)
            if (Directory.Exists(Path.Combine(folder.FullName, "milestone-0")))
                return Path.Combine(folder.FullName, "milestone-0");
        throw new DirectoryNotFoundException("Run the tests from inside the repository.");
    }
}
