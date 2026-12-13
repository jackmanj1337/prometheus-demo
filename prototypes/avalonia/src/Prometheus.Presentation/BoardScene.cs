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

    public static IReadOnlyCollection<Tile> ObjectivesOf(Pack pack) =>
        pack.Objectives.Values.SelectMany(o => o.Victory).OfType<SeizeRule>().Select(rule => rule.Tile).Distinct().ToList();
}

public sealed record BoardUnit(string Sprite, string Faction, Tile Tile, int Hp, int MaxHp, bool HasActed = false);
