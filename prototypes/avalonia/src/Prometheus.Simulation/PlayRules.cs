namespace Prometheus.Simulation;

/// <summary>What must be true of a pack before it can be played. A pack being edited may break these.</summary>
public static class PlayRules
{
    /// <summary>Every problem that blocks play.</summary>
    public static IReadOnlyList<Problem> Check(Pack pack)
    {
        var problems = new List<Problem>();
        void Add(ProblemCode code, params object[] at) => problems.Add(new Problem(code, Problem.Path(at)));

        var map = new Map(pack);
        bool IsWall(Tile tile) => map.At(tile) is { Cost: null };

        var taken = new HashSet<Tile>();
        foreach (var (i, unit) in pack.Units.Index())
        {
            if (map.At(unit.Tile) is null) Add(ProblemCode.UnitOutsideMap, "units", i, "tile");
            if (IsWall(unit.Tile)) Add(ProblemCode.UnitOnWall, "units", i, "tile");
            if (!taken.Add(unit.Tile)) Add(ProblemCode.OverlappingUnits, "units", i, "tile");
        }

        var played = PlayedAlliances(pack);
        if (played.Count == 0) Add(ProblemCode.MissingObjective, "factions");
        foreach (var alliance in played)
        {
            var victory = pack.Objectives.GetValueOrDefault(alliance)?.Victory ?? [];
            if (victory.Count == 0) Add(ProblemCode.MissingObjective, "objectives", alliance, "victory");
            var factions = pack.Factions.Where(f => f.Alliance == alliance).Select(f => f.Id).ToHashSet();
            if (!pack.Units.Any(unit => unit.CanSeize && factions.Contains(unit.Faction)))
                foreach (var (i, rule) in victory.Index())
                    if (rule is SeizeRule) Add(ProblemCode.NoEligibleUnit, "objectives", alliance, "victory", i);
        }

        foreach (var (alliance, rules) in pack.Objectives)
        {
            foreach (var (i, rule) in rules.Victory.Index())
                if (rule is SeizeRule seize && (map.At(seize.Tile) is null || IsWall(seize.Tile)))
                    Add(ProblemCode.InvalidObjectiveTile, "objectives", alliance, "victory", i, "tile");
            foreach (var (i, rule) in rules.Defeat.Index())
                if (rule is ProtectRule protect && pack.Units.All(unit => unit.Id != protect.Unit))
                    Add(ProblemCode.MissingProtectedUnit, "objectives", alliance, "defeat", i, "unit");
        }
        return problems;
    }

    /// <summary>Alliances with a faction that a person controls.</summary>
    public static IReadOnlyList<string> PlayedAlliances(Pack pack) =>
        pack.Factions.Where(f => f.Controller == Controller.Person).Select(f => f.Alliance).Distinct().ToList();
}
