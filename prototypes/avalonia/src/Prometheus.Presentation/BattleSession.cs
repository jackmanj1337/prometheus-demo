using Prometheus.Simulation;

namespace Prometheus.Presentation;

/// <summary>Something the selected unit can do from where it would stand. Attacks carry their forecast.</summary>
public sealed record Choice(BattleAction Action, IReadOnlyList<StrikeForecast> Forecast);

/// <summary>
/// One person playing a battle: which unit is selected, where it would move, and what it could then do.
/// Selecting and moving change nothing until <see cref="Commit"/>.
/// </summary>
public sealed class BattleSession(Pack pack, long seed)
{
    private readonly List<Rejection> _rejected = [];
    private int _actions;

    public Pack Pack => pack;
    public long Seed => seed;
    public Battle Battle { get; } = new(pack, seed);
    public UnitView? Selected { get; private set; }
    public Tile? Destination { get; private set; }
    public IReadOnlyList<Tile> Reachable => Selected is { } unit ? Battle.ReachableTiles(unit.Unit.Id) : [];

    /// <summary>The same form the headless runner writes.</summary>
    public BattleLog Log => new(_rejected, Battle.Result, Battle.Events);

    /// <summary>Select a ready unit, choose where the selected one would stand, or clear the selection.</summary>
    public void Choose(Tile tile)
    {
        if (Battle.Result is not null) return;
        if (Selected is not null && Reachable.Contains(tile))
        {
            Destination = tile;
            return;
        }
        Selected = Battle.Units.FirstOrDefault(
            u => u.Tile == tile && u.Unit.Faction == Battle.CurrentFaction.Id && !u.HasActed);
        Destination = Selected?.Tile;
    }

    public void Cancel() => (Selected, Destination) = (null, null);

    public IReadOnlyList<Choice> Choices
    {
        get
        {
            if (Selected is not { } unit || Destination is not { } to) return [];
            var id = unit.Unit.Id;
            var choices = Battle.TargetsFrom(id, to)
                .Select(target => new Choice(new BattleAction(ActionKind.Attack, id, to, target), Battle.Forecast(id, to, target)))
                .ToList();
            if (Battle.CanSeizeAt(id, to)) choices.Add(new Choice(new BattleAction(ActionKind.Seize, id, to), []));
            choices.Add(new Choice(new BattleAction(ActionKind.Wait, id, to), []));
            return choices;
        }
    }

    public void Commit(BattleAction action)
    {
        if (Battle.Submit(action) is { } reason) _rejected.Add(new Rejection(_actions, reason));
        _actions++;
        Cancel();
    }

    public void EndPhase() => Commit(new BattleAction(ActionKind.EndPhase));

    public BoardScene Scene => new(
        pack,
        Battle.Units.Select(u => new BoardUnit(
            u.Unit.Sprite, u.Unit.Faction,
            u.Unit.Id == Selected?.Unit.Id ? Destination!.Value : u.Tile,
            u.Hp, u.Unit.Hp, u.HasActed)).ToList(),
        BoardScene.ObjectivesOf(pack))
    {
        Selected = Selected?.Tile,
        Destination = Destination == Selected?.Tile ? null : Destination,
        Reachable = Reachable,
        Targets = Choices.Where(c => c.Action.Target is not null)
            .Select(c => Battle.Units.Single(u => u.Unit.Id == c.Action.Target).Tile).ToList(),
    };
}
