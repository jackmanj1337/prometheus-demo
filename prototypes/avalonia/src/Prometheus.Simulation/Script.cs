namespace Prometheus.Simulation;

/// <summary>
/// A battle kept to continue later. Only what the person decided is kept, because the rules give the rest again.
/// The pack goes with it, so that a battle never continues with different numbers.
/// </summary>
public sealed record KeptBattle(Pack Pack, long Seed, IReadOnlyList<BattleAction> Actions, BattleSetup? Setup = null);

/// <summary>A prepared battle: a seed, an optional starting state and a person's actions.</summary>
public sealed record Script(string Id, long Seed, IReadOnlyList<BattleAction> Actions, BattleSetup? Setup = null)
{
    public BattleLog Play(Pack pack)
    {
        // An illegal action is part of a test. An incomplete one is a mistake in the file.
        for (var i = 0; i < Actions.Count; i++)
            if (Actions[i] is { Do: not ActionKind.EndPhase } action && (action.Unit is null || action.To is null))
                throw new InvalidDataException($"Action {i} needs a unit and a tile.");

        var battle = new Battle(pack, Seed, Setup);
        var rejected = new List<Rejection>();
        for (var i = 0; i < Actions.Count; i++)
            if (battle.Submit(Actions[i]) is { } reason)
                rejected.Add(new Rejection(i, reason));
        return new BattleLog(rejected, battle.Result, battle.Events);
    }
}
