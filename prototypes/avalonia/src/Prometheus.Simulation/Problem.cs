namespace Prometheus.Simulation;

/// <summary>Everything that can be wrong with a pack. The first group stops it opening.</summary>
public enum ProblemCode
{
    InvalidJson, UnknownVersion, UnknownField, MissingField, WrongType, UnevenGrid, UnknownReference, DuplicateId,

    MissingObjective, NoEligibleUnit, InvalidObjectiveTile, MissingProtectedUnit,
    UnitOutsideMap, UnitOnWall, OverlappingUnits,
}

/// <param name="At">A path into the file such as /units/3/tile, counting from 0.</param>
public sealed record Problem(ProblemCode Code, string At)
{
    /// <summary>Join names and positions into a path, escaping as JSON Pointer does.</summary>
    public static string Path(params object[] parts) =>
        string.Concat(parts.Select(part => "/" + part.ToString()!.Replace("~", "~0").Replace("/", "~1")));

    /// <summary>What is wrong and what to do, for the person editing the pack.</summary>
    public string Explain() => Code switch
    {
        ProblemCode.InvalidJson => "This is not a valid JSON file.",
        ProblemCode.UnknownVersion => "This pack uses a format version the editor does not know.",
        ProblemCode.UnknownField => "The format has no such field.",
        ProblemCode.MissingField => "This field is required.",
        ProblemCode.WrongType => "This value has the wrong type.",
        ProblemCode.UnevenGrid => "Map rows must all have the same length, and at least one tile.",
        ProblemCode.UnknownReference => "This name, symbol or choice is not defined.",
        ProblemCode.DuplicateId => "This ID is already used.",
        ProblemCode.MissingObjective when At == "/factions" => "No faction is controlled by a person.",
        ProblemCode.MissingObjective => "The player's side has no way to win. Add a Seize objective.",
        ProblemCode.NoEligibleUnit => "Nobody on this side can seize. Select a unit and tick Can seize.",
        ProblemCode.InvalidObjectiveTile => "The objective is on a wall or off the map. Move it.",
        ProblemCode.MissingProtectedUnit => "The protected unit is not in this pack. Choose another.",
        ProblemCode.UnitOutsideMap => "This unit is off the map. Move it.",
        ProblemCode.UnitOnWall => "This unit is on a wall. Move it or change the terrain.",
        ProblemCode.OverlappingUnits => "Another unit is already on this tile. Move one of them.",
        _ => Code.ToString(),
    };
}
