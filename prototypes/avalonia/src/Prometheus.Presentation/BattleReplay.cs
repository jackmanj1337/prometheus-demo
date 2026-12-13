using Prometheus.Simulation;

namespace Prometheus.Presentation;

/// <summary>A unit as the person currently sees it, which may be behind the battle.</summary>
public sealed record ShownUnit(Unit Unit, Tile Tile, int Hp, bool HasActed = false, bool Fallen = false);

/// <summary>
/// The battle decides a whole enemy phase at once. This shows the resulting events one at a time, keeping its own
/// picture of the units, so that a person can follow them. It only reads events and never affects the battle.
/// </summary>
public sealed class BattleReplay
{
    private readonly Pack _pack;
    private readonly Battle _battle;
    private readonly List<ShownUnit> _units;
    private string? _actor;
    private int _next;

    public BattleReplay(Pack pack, BattleSetup? setup, Battle battle)
    {
        (_pack, _battle) = (pack, battle);
        _units = pack.Units.Where(u => setup?.Remove?.Contains(u.Id) != true).Select(u =>
        {
            var change = setup?.Units?.GetValueOrDefault(u.Id);
            return new ShownUnit(u, change?.Tile ?? u.Tile, change?.Hp ?? u.Hp);
        }).ToList();
    }

    /// <summary>The event being shown, or null when everything that happened has been shown.</summary>
    public BattleEvent? Current { get; private set; }

    public IReadOnlyList<ShownUnit> Units => _units;
    public int Turn { get; private set; }
    public string Faction { get; private set; } = "";

    /// <summary>The enemy move being shown, tile by tile. One tile means the unit stays. Otherwise empty.</summary>
    public IReadOnlyList<Tile> Path { get; private set; } = [];
    public string? Walker => Path.Count > 0 ? _actor : null;

    /// <summary>Everything shown so far.</summary>
    public IEnumerable<BattleEvent> Shown => _battle.Events.Take(_next);

    /// <summary>The current action and what has followed from it so far.</summary>
    public IReadOnlyList<BattleEvent> Exchange
    {
        get
        {
            var shown = Shown.ToList();
            var start = shown.FindLastIndex(e => e is ActionCommitted or PhaseStarted);
            return shown[Math.Max(0, start)..];
        }
    }

    /// <summary>How long the current event needs at normal speed.</summary>
    public TimeSpan Duration => TimeSpan.FromMilliseconds(Current switch
    {
        PhaseStarted => 1000,
        ActionCommitted => 550 + 170 * (Path.Count - 1),
        StrikeMade => 1100,
        null => 0,
        _ => 1000,
    });

    /// <summary>Finish the current event and go to the next one worth showing.</summary>
    public void Next()
    {
        if (Current is UnitDefeated fallen) _units.RemoveAll(u => u.Unit.Id == fallen.Unit);
        (Current, Path) = (null, []);
        while (_next < _battle.Events.Count)
        {
            var happened = _battle.Events[_next++];
            if (!Apply(happened)) continue;
            Current = happened;
            return;
        }
        FinishAction();
    }

    public void SkipToEnd()
    {
        while (Current is not null) Next();
    }

    /// <returns>Whether this event is worth stopping for.</returns>
    private bool Apply(BattleEvent happened)
    {
        switch (happened)
        {
            case PhaseStarted e:
                FinishAction();
                (Turn, Faction) = (e.Turn, e.Faction);
                for (var i = 0; i < _units.Count; i++) _units[i] = _units[i] with { HasActed = false };
                return true;
            case PhaseEnded:
                FinishAction();
                return false;
            case ActionCommitted e:
                FinishAction();
                _actor = e.Unit;
                var mine = _pack.Factions.Single(f => f.Id == Faction).Controller == Controller.Person;
                if (!mine) Path = PathTo(e);
                Change(e.Unit, u => u with { Tile = e.To });
                return !mine; // A person has just chosen their own move, so it needs no showing.
            case StrikeMade e:
                Change(e.Defender, u => u with { Hp = e.HpLeft });
                return true;
            case UnitDefeated e:
                Change(e.Unit, u => u with { Fallen = true });
                return true;
            case TileSeized:
                return true;
            default:
                return false;
        }
    }

    /// <summary>A unit looks ready until its whole action has been shown.</summary>
    private void FinishAction()
    {
        if (_actor is { } id) Change(id, u => u with { HasActed = true });
        _actor = null;
    }

    private void Change(string id, Func<ShownUnit, ShownUnit> change)
    {
        var i = _units.FindIndex(u => u.Unit.Id == id);
        if (i >= 0) _units[i] = change(_units[i]);
    }

    private IReadOnlyList<Tile> PathTo(ActionCommitted move)
    {
        string AllianceOf(Unit unit) => _pack.Factions.Single(f => f.Id == unit.Faction).Alliance;
        var side = AllianceOf(_units.Single(u => u.Unit.Id == move.Unit).Unit);
        var blocked = _units.Where(u => AllianceOf(u.Unit) != side).Select(u => u.Tile).ToHashSet();
        return _battle.Map.PathTo(move.From, move.To, blocked.Contains);
    }
}
