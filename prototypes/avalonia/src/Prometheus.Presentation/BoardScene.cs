using Prometheus.Simulation;

namespace Prometheus.Presentation;

/// <summary>Everything <see cref="BoardView"/> draws. Built from a pack being edited or from a battle.</summary>
public sealed record BoardScene(Pack Pack, IReadOnlyList<BoardUnit> Units, IReadOnlyCollection<Tile> Objectives)
{
    public Tile? Selected { get; init; }
    /// <summary>Where something would land: a unit being dragged, or a move not yet committed.</summary>
    public Tile? Destination { get; init; }
    public IReadOnlyCollection<Tile> Reachable { get; init; } = [];
    public IReadOnlyCollection<Tile> Targets { get; init; } = [];
    public IReadOnlyCollection<Tile> Problems { get; init; } = [];
    /// <summary>The tile being pointed at with any device.</summary>
    public Tile? Cursor { get; init; }
    /// <summary>A move being shown, tile by tile.</summary>
    public IReadOnlyList<Tile> Path { get; init; } = [];
    /// <summary>Words across the middle of the map.</summary>
    public string? Banner { get; init; }
    public Popup? Popup { get; init; }

    public static IReadOnlyCollection<Tile> ObjectivesOf(Pack pack) =>
        pack.Objectives.Values.SelectMany(o => o.Victory).OfType<SeizeRule>().Select(rule => rule.Tile).Distinct().ToList();
}

public sealed record BoardUnit(string Sprite, string Faction, Tile Tile, int Hp, int MaxHp, bool HasActed = false)
{
    /// <summary>Where to draw a unit that is between tiles, as column and row.</summary>
    public (double Column, double Row)? At { get; init; }
    /// <summary>Just defeated, and about to disappear.</summary>
    public bool Fallen { get; init; }
}

public enum PopupKind { Miss, Damage, Critical }

/// <summary>A short word or number over a unit, such as the damage it just took.</summary>
public sealed record Popup(Tile Tile, string Text, PopupKind Kind);
