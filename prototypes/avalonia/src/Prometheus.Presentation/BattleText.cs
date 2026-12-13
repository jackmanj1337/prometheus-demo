using Prometheus.Simulation;

namespace Prometheus.Presentation;

/// <summary>Battle events and choices in words.</summary>
public sealed class BattleText(Pack pack)
{
    private readonly Dictionary<string, string> _names = pack.Units.ToDictionary(u => u.Id, u => u.Name);

    private string Name(string id) => _names.GetValueOrDefault(id, id);

    public string Describe(BattleEvent happened) => happened switch
    {
        BattleStarted e => $"Battle starts with seed {e.Seed}",
        PhaseStarted e => $"Turn {e.Turn}: {e.Faction} phase",
        PhaseEnded e => $"{e.Faction} phase ends",
        ActionCommitted { Do: ActionKind.Attack } e => $"{Moved(e)} and attacks {Name(e.Target!)}",
        ActionCommitted { Do: ActionKind.Seize } e => $"{Moved(e)} and seizes",
        ActionCommitted e => $"{Moved(e)} and waits",
        StrikeMade { Hit: false } e => $"   {Name(e.Attacker)} misses {Name(e.Defender)} ({e.HitChance}% to hit)",
        StrikeMade e => $"   {Name(e.Attacker)} {(e.Crit ? "critically hits" : "hits")} {Name(e.Defender)} for {e.Damage}, leaving {e.HpLeft}",
        UnitDefeated e => $"   {Name(e.Unit)} falls",
        TileSeized e => $"{Name(e.Unit)} seized ({e.Tile})",
        BattleEnded e => Describe(new BattleResult(e.Alliance, e.Outcome, e.Reason)),
        _ => happened.ToString(),
    };

    public string Describe(BattleResult result) =>
        $"{(result.Outcome == Outcome.Victory ? "Victory" : "Defeat")} for {result.Alliance}: " + result.Reason switch
        {
            EndReason.Seize => "the objective was seized",
            EndReason.Protect => "a protected unit fell",
            EndReason.TurnLimit => "the turn limit passed",
            _ => result.Reason.ToString(),
        };

    public string Describe(Choice choice) => choice.Action.Do switch
    {
        ActionKind.Attack => $"Attack {Name(choice.Action.Target!)}\n" + string.Join("\n", choice.Forecast.Select(s =>
            $"{Name(s.Attacker)}: {s.HitChance}% hit, {s.Damage} damage, {s.CritChance}% crit")),
        ActionKind.Seize => "Seize",
        _ => "Wait here",
    };

    private string Moved(ActionCommitted e) =>
        e.From == e.To ? $"{Name(e.Unit)} stays at ({e.To})" : $"{Name(e.Unit)} moves ({e.From}) to ({e.To})";
}
