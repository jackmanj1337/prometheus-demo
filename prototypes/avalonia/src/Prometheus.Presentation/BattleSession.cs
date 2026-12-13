using Prometheus.Simulation;

namespace Prometheus.Presentation;

/// <summary>Something the selected unit can do from where it would stand. Attacks carry their forecast.</summary>
public sealed record Choice(BattleAction Action, IReadOnlyList<StrikeForecast> Forecast);

/// <summary>What the person is being asked for. Every input device moves through the same steps.</summary>
public enum PlayStep
{
    PickUnit, PickTile, PickAction, Forecast,
    /// <summary>Nothing is asked: events that already happened are still being shown.</summary>
    Watching,
    Over,
}

/// <summary>
/// One person playing a battle: which unit is selected, where it would move, whom it would attack, and how much
/// of what happened has been shown. Nothing reaches the battle until <see cref="Commit"/> or <see cref="EndPhase"/>.
/// Knows nothing about screens or input devices.
/// </summary>
public sealed class BattleSession
{
    private readonly List<Rejection> _rejected = [];
    private readonly List<BattleAction> _actions = [];
    private readonly Person _person;
    private string? _selected;

    /// <param name="played">Actions to repeat without showing them, when continuing a battle.</param>
    public BattleSession(Pack pack, long seed, BattleSetup? setup = null, IReadOnlyList<BattleAction>? played = null)
    {
        Pack = pack;
        Seed = seed;
        Setup = setup;
        _person = new Person(pack);
        Battle = new Battle(pack, seed, setup);
        Replay = new BattleReplay(pack, setup, Battle);
        Replay.Next();
        foreach (var action in played ?? []) Commit(action);
        if (played is not null) Replay.SkipToEnd();
    }

    public Pack Pack { get; }
    public long Seed { get; }
    public BattleSetup? Setup { get; }
    public Battle Battle { get; }
    public BattleReplay Replay { get; }

    /// <summary>Everything the person has committed, in order.</summary>
    public IReadOnlyList<BattleAction> Actions => _actions;

    public UnitView? Selected => Battle.Units.FirstOrDefault(u => u.Unit.Id == _selected);
    public Tile? Destination { get; private set; }
    /// <summary>The attack whose forecast is open.</summary>
    public Choice? Aim { get; private set; }

    /// <summary>The same form the headless runner writes.</summary>
    public BattleLog Log => new(_rejected, Battle.Result, Battle.Events);

    public PlayStep Step =>
        Replay.Current is not null ? PlayStep.Watching
        : Battle.Result is not null ? PlayStep.Over
        : _selected is null ? PlayStep.PickUnit
        : Destination is null ? PlayStep.PickTile
        : Aim is null ? PlayStep.PickAction
        : PlayStep.Forecast;

    /// <summary>Units that can still act in this phase, in pack order.</summary>
    public IReadOnlyList<UnitView> Ready => Battle.Result is not null ? []
        : Battle.Units.Where(u => u.Unit.Faction == Battle.CurrentFaction.Id && !u.HasActed).ToList();

    public IReadOnlyList<Tile> Reachable => _selected is null ? [] : Battle.ReachableTiles(_selected);

    /// <summary>Only legal actions, from where the unit would stand.</summary>
    public IReadOnlyList<Choice> Choices
    {
        get
        {
            if (_selected is not { } id || Destination is not { } to) return [];
            var choices = AttacksFrom(id, to);
            if (Battle.CanSeizeAt(id, to)) choices.Add(new Choice(new BattleAction(ActionKind.Seize, id, to), []));
            choices.Add(new Choice(new BattleAction(ActionKind.Wait, id, to), []));
            return choices;
        }
    }

    /// <summary>Units the selected one could attack: from where it would stand, or from anywhere it can reach.</summary>
    public IReadOnlyList<string> Targets => _selected is not { } id ? []
        : Destination is { } to ? Battle.TargetsFrom(id, to)
        : Reachable.SelectMany(tile => Battle.TargetsFrom(id, tile)).Distinct().ToList();

    /// <summary>Choose whatever a tile means in the current step. A tile that means nothing changes nothing.</summary>
    public void Choose(Tile tile)
    {
        var ready = Ready.FirstOrDefault(u => u.Tile == tile);
        switch (Step)
        {
            case PlayStep.PickUnit:
                _selected = ready?.Unit.Id;
                break;
            case PlayStep.PickTile when Reachable.Contains(tile):
                Destination = tile;
                break;
            case PlayStep.PickTile when ready is not null:
                _selected = ready.Unit.Id;
                break;
            case PlayStep.PickTile when AttacksFrom(_selected!, Selected!.Tile).Find(c => TileOf(c) == tile) is { } attack:
                Destination = Selected.Tile;
                Aim = attack;
                break;
            case PlayStep.PickTile when Battle.Units.All(u => u.Tile != tile):
                Back();
                break;
            case PlayStep.PickAction or PlayStep.Forecast when Choices.FirstOrDefault(c => TileOf(c) == tile) is { } attack:
                Aim = attack;
                break;
            case PlayStep.PickAction when Reachable.Contains(tile):
                Destination = tile;
                break;
        }
    }

    /// <summary>Open the forecast of an attack.</summary>
    public void AimAt(Choice attack) => Aim = attack;

    /// <summary>Open the forecast of the next or previous target.</summary>
    public void AimAtNext(int step)
    {
        var attacks = Choices.Where(c => c.Action.Do == ActionKind.Attack).ToList();
        var now = attacks.FindIndex(c => c.Action == Aim?.Action);
        if (now >= 0) Aim = attacks[(now + step + attacks.Count) % attacks.Count];
    }

    /// <summary>Take back one step: the forecast, then the move, then the selection.</summary>
    public void Back()
    {
        if (Aim is not null) Aim = null;
        else if (Destination is not null) Destination = null;
        else _selected = null;
    }

    public void Commit(BattleAction action)
    {
        Cancel();
        if (Battle.Submit(action) is { } reason) _rejected.Add(new Rejection(_actions.Count, reason));
        _actions.Add(action);
        Replay.Next();
    }

    public void EndPhase() => Commit(new BattleAction(ActionKind.EndPhase));

    /// <summary>Forget the selection and the uncommitted move.</summary>
    public void Cancel() => (_selected, Destination, Aim) = (null, null, null);

    /// <param name="cursor">The tile being pointed at, shown while a tile is being chosen.</param>
    /// <param name="progress">How far the event being shown has got, from 0 to 1.</param>
    public BoardScene Scene(Tile? cursor = null, double progress = 1)
    {
        var scene = new BoardScene(Pack, Replay.Units.Select(u => Shown(u, progress)).ToList(), BoardScene.ObjectivesOf(Pack))
        {
            Cursor = Step is PlayStep.PickUnit or PlayStep.PickTile ? cursor : null,
        };
        if (Step == PlayStep.Watching)
            return scene with
            {
                Path = Replay.Path, Banner = Banner(Replay.Current!), Popup = Popup(Replay.Current!),
                Selected = Replay.Path.Count > 0 ? Replay.Path[0] : null,
                Destination = Replay.Path.Count > 1 ? Replay.Path[^1] : null,
            };

        var targets = Targets;
        return scene with
        {
            Selected = Selected?.Tile,
            Destination = Destination == Selected?.Tile ? null : Destination,
            Reachable = Aim is null ? Reachable : [],
            Targets = Battle.Units.Where(u => Aim is { } aim ? aim.Action.Target == u.Unit.Id : targets.Contains(u.Unit.Id))
                .Select(u => u.Tile).ToList(),
        };
    }

    private BoardUnit Shown(ShownUnit unit, double progress)
    {
        var here = unit.Unit.Id == _selected && Destination is { } to ? to : unit.Tile;
        var walking = Replay.Walker == unit.Unit.Id && Replay.Path.Count > 1;
        return new BoardUnit(unit.Unit.Sprite, unit.Unit.Faction, here, unit.Hp, unit.Unit.Hp, unit.HasActed && Step != PlayStep.Over)
        {
            Fallen = unit.Fallen,
            At = walking ? Along(Replay.Path, progress) : null,
        };
    }

    private static (double, double) Along(IReadOnlyList<Tile> path, double progress)
    {
        // Arrive a little early, so that the unit is seen standing before it strikes.
        var place = Math.Clamp(progress * 1.25, 0, 1) * (path.Count - 1);
        var (a, b) = (path[(int)place], path[Math.Min((int)place + 1, path.Count - 1)]);
        var part = place - (int)place;
        return (a.Column + (b.Column - a.Column) * part, a.Row + (b.Row - a.Row) * part);
    }

    private string? Banner(BattleEvent shown) =>
        shown is PhaseStarted phase ? $"Turn {phase.Turn}: {_person.Turn(phase.Faction)}" : null;

    private Popup? Popup(BattleEvent shown)
    {
        Tile At(string id) => Replay.Units.Single(u => u.Unit.Id == id).Tile;
        return shown switch
        {
            StrikeMade { Hit: false } e => new Popup(At(e.Defender), "MISS", PopupKind.Miss),
            StrikeMade { Damage: 0 } e => new Popup(At(e.Defender), "NO DAMAGE", PopupKind.Miss),
            StrikeMade { Crit: true } e => new Popup(At(e.Defender), $"CRITICAL -{e.Damage}", PopupKind.Critical),
            StrikeMade e => new Popup(At(e.Defender), $"-{e.Damage}", PopupKind.Damage),
            UnitDefeated e => new Popup(At(e.Unit), "DEFEATED", PopupKind.Damage),
            TileSeized e => new Popup(e.Tile, "SEIZED", PopupKind.Critical),
            _ => null,
        };
    }

    private Tile? TileOf(Choice choice) => Battle.Units.FirstOrDefault(u => u.Unit.Id == choice.Action.Target)?.Tile;

    private List<Choice> AttacksFrom(string id, Tile to) => Battle.TargetsFrom(id, to)
        .Select(target => new Choice(new BattleAction(ActionKind.Attack, id, to, target), Battle.Forecast(id, to, target)))
        .ToList();
}
