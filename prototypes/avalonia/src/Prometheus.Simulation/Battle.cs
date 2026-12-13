namespace Prometheus.Simulation;

/// <summary>Changes to the authored starting state, for tests and playtests.</summary>
public sealed record BattleSetup(
    int Turn = 1, IReadOnlyList<string>? Remove = null, IReadOnlyDictionary<string, UnitSetup>? Units = null);

public sealed record UnitSetup(Tile? Tile = null, int? Hp = null, int? Mov = null);

/// <summary>A snapshot of a living unit for display.</summary>
public sealed record UnitView(Unit Unit, string Alliance, Tile Tile, int Hp, int Mov, bool HasActed);

/// <summary>
/// One battle in progress. Give it a person's actions with <see cref="Submit"/>; it plays the AI phases
/// itself before returning. The queries never change the battle, so an interface may call them freely.
/// </summary>
public sealed class Battle
{
    private sealed class UnitState(Unit unit)
    {
        public Unit Unit { get; } = unit;
        public Tile Tile { get; set; } = unit.Tile;
        public int Hp { get; set; } = unit.Hp;
        public int Mov { get; set; } = unit.Mov;
        public bool HasActed { get; set; }
    }

    private readonly Pack _pack;
    private readonly Dice _dice;
    private readonly List<UnitState> _living;
    private readonly Dictionary<string, string> _allianceOf;
    private readonly HashSet<(string Alliance, Tile Tile)> _seized = [];
    private readonly List<BattleEvent> _events = [];
    private int _faction;

    public Battle(Pack pack, long seed, BattleSetup? setup = null)
    {
        // Without a person there is nobody to wait for, and AI phases could follow one another for ever.
        if (pack.Factions.All(f => f.Controller != Controller.Person))
            throw new InvalidDataException("A battle needs a faction controlled by a person.");

        _pack = pack;
        _dice = new Dice(seed);
        Map = new Map(pack);
        _allianceOf = pack.Factions.ToDictionary(f => f.Id, f => f.Alliance);
        _living = pack.Units.Select(u => new UnitState(u)).ToList();
        Turn = setup?.Turn ?? 1;
        Apply(setup);

        _events.Add(new BattleStarted(seed, Turn));
        StartPhase();
        PlayAiPhases();
    }

    public Map Map { get; }
    public int Turn { get; private set; }
    public Faction CurrentFaction => _pack.Factions[_faction];
    public BattleResult? Result { get; private set; }
    public IReadOnlyList<BattleEvent> Events => _events;

    /// <summary>Living units in pack order.</summary>
    public IReadOnlyList<UnitView> Units => _living
        .Select(u => new UnitView(u.Unit, AllianceOf(u), u.Tile, u.Hp, u.Mov, u.HasActed)).ToList();

    /// <summary>Tiles where a unit could stop, including its own, by row and then column.</summary>
    public IReadOnlyList<Tile> ReachableTiles(string unit) => Reachable(Find(unit));

    /// <summary>Units this one could attack from a tile, in pack order.</summary>
    public IReadOnlyList<string> TargetsFrom(string unit, Tile tile) =>
        InRange(Find(unit), tile).Select(u => u.Unit.Id).ToList();

    public bool CanSeizeAt(string unit, Tile tile) => CanSeize(Find(unit), tile);

    /// <summary>The strikes an attack from a tile would lead to, if nobody falls first.</summary>
    public IReadOnlyList<StrikeForecast> Forecast(string attacker, Tile from, string defender) =>
        Forecast(Find(attacker), from, Find(defender));

    /// <summary>Carry out an action, or say why not and change nothing.</summary>
    public RejectReason? Submit(BattleAction action)
    {
        if (Result is not null) return RejectReason.BattleOver;
        if (action.Do == ActionKind.EndPhase)
        {
            EndPhase();
            PlayAiPhases();
            return null;
        }

        var unit = _living.Find(u => u.Unit.Id == action.Unit);
        if (unit is null || unit.Unit.Faction != CurrentFaction.Id) return RejectReason.NotYourUnit;
        if (unit.HasActed) return RejectReason.AlreadyActed;
        if (action.To is not { } to || !Reachable(unit).Contains(to)) return RejectReason.CannotReach;
        if (action.Do == ActionKind.Attack && InRange(unit, to).All(u => u.Unit.Id != action.Target))
            return RejectReason.InvalidTarget;
        if (action.Do == ActionKind.Seize && !CanSeize(unit, to)) return RejectReason.CannotSeize;

        Commit(unit, to, action.Do, action.Do == ActionKind.Attack ? Find(action.Target!) : null);
        return null;
    }

    private void Apply(BattleSetup? setup)
    {
        foreach (var id in setup?.Remove ?? []) _living.Remove(Find(id));
        foreach (var (id, change) in setup?.Units ?? new Dictionary<string, UnitSetup>())
        {
            var unit = Find(id);
            unit.Tile = change.Tile ?? unit.Tile;
            unit.Hp = change.Hp ?? unit.Hp;
            unit.Mov = change.Mov ?? unit.Mov;
        }
    }

    private UnitState Find(string id) => _living.Find(u => u.Unit.Id == id)
        ?? throw new ArgumentException($"No living unit is called '{id}'.");

    private string AllianceOf(UnitState unit) => _allianceOf[unit.Unit.Faction];

    private bool Hostile(UnitState a, UnitState b) => AllianceOf(a) != AllianceOf(b);

    private List<StrikeForecast> Forecast(UnitState attacker, Tile from, UnitState defender) =>
        Combat.Forecast(_pack, Map, new Combatant(attacker.Unit, from), new Combatant(defender.Unit, defender.Tile));

    private List<Tile> Reachable(UnitState unit)
    {
        var others = _living.Where(u => u != unit).ToList();
        var enemyTiles = others.Where(u => Hostile(u, unit)).Select(u => u.Tile).ToHashSet();
        var taken = others.Select(u => u.Tile).ToHashSet();
        return Map.CostsFrom(unit.Tile, unit.Mov, enemyTiles.Contains).Keys
            .Where(tile => tile == unit.Tile || !taken.Contains(tile))
            .OrderBy(tile => tile.Row).ThenBy(tile => tile.Column).ToList();
    }

    private List<UnitState> InRange(UnitState unit, Tile from)
    {
        var weapon = _pack.Weapons[unit.Unit.Weapon];
        return _living.Where(u => Hostile(u, unit) && weapon.Reaches(from.DistanceTo(u.Tile))).ToList();
    }

    private bool CanSeize(UnitState unit, Tile tile) =>
        unit.Unit.CanSeize
        && _pack.Objectives.GetValueOrDefault(AllianceOf(unit)) is { } objectives
        && objectives.Victory.OfType<SeizeRule>().Any(rule => rule.Tile == tile);

    private void Commit(UnitState unit, Tile to, ActionKind kind, UnitState? target)
    {
        var from = unit.Tile;
        var name = kind switch
        {
            ActionKind.Attack => "attack",
            ActionKind.Wait => "wait",
            ActionKind.Seize => "seize",
            _ => throw new ArgumentOutOfRangeException(nameof(kind)),
        };
        var record = $"{unit.Unit.Id}|{from}|{to}|{name}|{target?.Unit.Id ?? "-"}";
        unit.Tile = to;
        unit.HasActed = true;
        _events.Add(new ActionCommitted(unit.Unit.Id, from, to, kind, target?.Unit.Id));

        if (target is not null) Fight(unit, target, _dice.DrawsFor(record));
        if (kind == ActionKind.Seize)
        {
            _seized.Add((AllianceOf(unit), to));
            _events.Add(new TileSeized(unit.Unit.Id, to));
        }
        _dice.Commit(record);
        if (kind != ActionKind.Wait) CheckObjectives();
    }

    private void Fight(UnitState attacker, UnitState defender, Func<int> draw)
    {
        foreach (var strike in Forecast(attacker, attacker.Tile, defender))
        {
            var struck = strike.Defender == defender.Unit.Id ? defender : attacker;
            int[] rolls = [draw(), draw()];
            var hit = Combat.Hits(rolls[0], rolls[1], strike.HitChance);
            int? critRoll = hit ? draw() : null;
            var crit = critRoll < strike.CritChance;
            var damage = !hit ? 0 : crit ? strike.Damage * Combat.CriticalMultiplier : strike.Damage;
            struck.Hp = Math.Max(0, struck.Hp - damage);
            _events.Add(new StrikeMade(
                strike.Attacker, strike.Defender, strike.HitChance, rolls, hit,
                strike.CritChance, critRoll, crit, damage, struck.Hp));
            if (struck.Hp > 0) continue;

            _living.Remove(struck);
            _events.Add(new UnitDefeated(struck.Unit.Id));
            return;
        }
    }

    private void StartPhase()
    {
        foreach (var unit in _living) unit.HasActed = false;
        _events.Add(new PhaseStarted(Turn, CurrentFaction.Id));
    }

    private void EndPhase()
    {
        _events.Add(new PhaseEnded(Turn, CurrentFaction.Id));
        _dice.Commit($"end_phase|{CurrentFaction.Id}");
        _faction = (_faction + 1) % _pack.Factions.Count;
        if (_faction == 0) Turn++;
        CheckObjectives();
        if (Result is null) StartPhase();
    }

    private void PlayAiPhases()
    {
        while (Result is null && CurrentFaction.Controller == Controller.Ai)
        {
            // The copy is safe: only a unit's own attack can make it fall during its phase.
            foreach (var unit in _living.Where(u => u.Unit.Faction == CurrentFaction.Id).ToList())
            {
                var (to, target) = Decide(unit);
                Commit(unit, to, target is null ? ActionKind.Wait : ActionKind.Attack, target);
                if (Result is not null) return;
            }
            EndPhase();
        }
    }

    /// <summary>Where an AI unit goes and whom it attacks. MinBy keeps the first of equals, as the ties require.</summary>
    private (Tile To, UnitState? Target) Decide(UnitState unit)
    {
        var hostiles = _living.Where(u => Hostile(u, unit)).ToList();
        if (hostiles.Count == 0) return (unit.Tile, null);

        var costs = Map.CostsFrom(unit.Tile);
        var connected = hostiles.Where(u => costs.ContainsKey(u.Tile)).ToList();
        var goal = connected.Count > 0
            ? connected.MinBy(u => costs[u.Tile])!
            : hostiles.MinBy(u => unit.Tile.DistanceTo(u.Tile))!;

        var reachable = Reachable(unit);
        var attackFrom = reachable.Where(tile => InRange(unit, tile).Count > 0).ToList();
        var to = (attackFrom.Count > 0 ? attackFrom : reachable).MinBy(tile => tile.DistanceTo(goal.Tile));
        return (to, InRange(unit, to).MinBy(u => to.DistanceTo(u.Tile)));
    }

    /// <summary>Every defeat rule is checked before any victory rule.</summary>
    private void CheckObjectives()
    {
        var alliances = _pack.Factions.Select(f => f.Alliance).Distinct()
            .Where(_pack.Objectives.ContainsKey).ToList();

        foreach (var alliance in alliances)
            foreach (var rule in _pack.Objectives[alliance].Defeat)
                if (DefeatReason(rule) is { } reason)
                {
                    End(alliance, Outcome.Defeat, reason);
                    return;
                }

        foreach (var alliance in alliances)
        {
            var rules = _pack.Objectives[alliance].Victory;
            if (rules.Count > 0 && rules.All(rule => rule is SeizeRule seize && _seized.Contains((alliance, seize.Tile))))
            {
                End(alliance, Outcome.Victory, EndReason.Seize);
                return;
            }
        }
    }

    private EndReason? DefeatReason(DefeatRule rule) => rule switch
    {
        ProtectRule protect when _living.All(u => u.Unit.Id != protect.Unit) => EndReason.Protect,
        TurnLimitRule limit when Turn > limit.Turns => EndReason.TurnLimit,
        _ => null,
    };

    private void End(string alliance, Outcome outcome, EndReason reason)
    {
        Result = new BattleResult(alliance, outcome, reason);
        _events.Add(new BattleEnded(Turn, alliance, outcome, reason));
    }
}
