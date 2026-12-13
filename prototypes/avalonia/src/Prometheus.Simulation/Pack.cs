using System.Text.Json.Serialization;

namespace Prometheus.Simulation;

/// <summary>An authored pack, exactly as the shared file describes it. Never changed by play.</summary>
public sealed record Pack(
    int FormatVersion,
    string Id,
    string Name,
    string PackVersion,
    string Status,
    IReadOnlyDictionary<string, Terrain> Terrain,
    IReadOnlyList<string> Grid,
    IReadOnlyDictionary<string, Weapon> Weapons,
    IReadOnlyList<Interaction> Interactions,
    IReadOnlyList<Faction> Factions,
    IReadOnlyList<Unit> Units,
    IReadOnlyDictionary<string, Objectives> Objectives);

/// <summary>A null cost means nothing can enter.</summary>
public sealed record Terrain(string Id, int? Cost, int Defense, int Dodge);

public sealed record Weapon(
    string Name, int Might, int Hit, int Crit, int Weight,
    IReadOnlyList<int> Range, AttackStat Attack, DefenseStat Defense)
{
    public bool Reaches(int distance) => distance >= Range[0] && distance <= Range[1];
}

/// <summary>Adjusts each strike made with <see cref="Weapon"/> on a unit holding <see cref="Against"/>.</summary>
public sealed record Interaction(string Weapon, string Against, int Hit, int Damage);

public sealed record Faction(string Id, string Alliance, Controller Controller);

public sealed record Unit(
    string Id, string Sprite, string Name, string Faction, Tile Tile,
    int Hp, int Str, int Mag, int Def, int Res, int Skl, int Spd, int Luk, int Mov,
    string Weapon, bool CanSeize);

/// <summary>Every victory rule must be met. Any defeat rule is enough.</summary>
public sealed record Objectives(IReadOnlyList<VictoryRule> Victory, IReadOnlyList<DefeatRule> Defeat);

[JsonPolymorphic(TypeDiscriminatorPropertyName = "type")]
[JsonDerivedType(typeof(SeizeRule), "seize")]
public abstract record VictoryRule;
public sealed record SeizeRule(Tile Tile) : VictoryRule;

[JsonPolymorphic(TypeDiscriminatorPropertyName = "type")]
[JsonDerivedType(typeof(ProtectRule), "protect")]
[JsonDerivedType(typeof(TurnLimitRule), "turn_limit")]
public abstract record DefeatRule;
public sealed record ProtectRule(string Unit) : DefeatRule;
public sealed record TurnLimitRule(int Turns) : DefeatRule;

public enum AttackStat { Str, Mag }
public enum DefenseStat { Def, Res }
public enum Controller { Person, Ai }

/// <summary>A map position counted from the top left, written as [column, row] in JSON.</summary>
public readonly record struct Tile(int Column, int Row)
{
    public int DistanceTo(Tile other) => Math.Abs(Column - other.Column) + Math.Abs(Row - other.Row);

    /// <summary>The form used in dice records.</summary>
    public override string ToString() => $"{Column},{Row}";
}
