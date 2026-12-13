using System.Text.Json.Serialization;

namespace Prometheus.Simulation;

public enum ActionKind { Attack, Wait, Seize, EndPhase }

/// <summary>A command. Moving and acting are one action. Ending a phase needs no unit or tile.</summary>
public sealed record BattleAction(ActionKind Do, string? Unit = null, Tile? To = null, string? Target = null);

/// <summary>Why an action was refused, in the order the reasons are checked.</summary>
public enum RejectReason
{
    BattleOver, NotYourUnit, AlreadyActed, CannotReach, InvalidTarget, CannotSeize,
}

public enum Outcome { Victory, Defeat }
public enum EndReason { Seize, Protect, TurnLimit }

public sealed record BattleResult(string Alliance, Outcome Outcome, EndReason Reason);

public sealed record Rejection(int Action, RejectReason Reason);

/// <summary>The saved form shared by the runner, the editor preview and the player app.</summary>
public sealed record BattleLog(
    IReadOnlyList<Rejection> Rejected, BattleResult? Result, IReadOnlyList<BattleEvent> Log);

[JsonPolymorphic(TypeDiscriminatorPropertyName = "event")]
[JsonDerivedType(typeof(BattleStarted), "battle_start")]
[JsonDerivedType(typeof(PhaseStarted), "phase_start")]
[JsonDerivedType(typeof(PhaseEnded), "phase_end")]
[JsonDerivedType(typeof(ActionCommitted), "action")]
[JsonDerivedType(typeof(StrikeMade), "strike")]
[JsonDerivedType(typeof(UnitDefeated), "defeated")]
[JsonDerivedType(typeof(TileSeized), "seized")]
[JsonDerivedType(typeof(BattleEnded), "battle_end")]
public abstract record BattleEvent;

public sealed record BattleStarted(long Seed, int Turn) : BattleEvent;
public sealed record PhaseStarted(int Turn, string Faction) : BattleEvent;
public sealed record PhaseEnded(int Turn, string Faction) : BattleEvent;
public sealed record ActionCommitted(string Unit, Tile From, Tile To, ActionKind Do, string? Target) : BattleEvent;
public sealed record StrikeMade(
    string Attacker, string Defender, int HitChance, IReadOnlyList<int> HitRolls, bool Hit,
    int CritChance, int? CritRoll, bool Crit, int Damage, int HpLeft) : BattleEvent;
public sealed record UnitDefeated(string Unit) : BattleEvent;
public sealed record TileSeized(string Unit, Tile Tile) : BattleEvent;
public sealed record BattleEnded(int Turn, string Alliance, Outcome Outcome, EndReason Reason) : BattleEvent;
