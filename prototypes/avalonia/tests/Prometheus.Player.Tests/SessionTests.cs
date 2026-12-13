using Prometheus.Presentation;
using Prometheus.Simulation;

namespace Prometheus.Player.Tests;

/// <summary>The steps and the replay without a window.</summary>
public sealed class SessionTests
{
    private static readonly Pack Reference = SuppliedContent.ReferencePack();

    public static TheoryData<string> Ids => new(Screen.Scripts.Select(s => s.Id));

    /// <summary>After every action of every script, what was shown ends up exactly as the battle has it.</summary>
    [Theory]
    [MemberData(nameof(Ids))]
    public void The_replay_always_catches_up_with_the_battle(string id)
    {
        var script = Screen.Script(id);
        var session = new BattleSession(Reference, script.Seed, script.Setup);
        Watch();
        foreach (var action in script.Actions)
        {
            session.Commit(action);
            Watch();
        }
        Assert.Equal(Json.Write(script.Play(Reference)), Json.Write(session.Log));
        Assert.Equal(session.Battle.Events, session.Replay.Shown);

        void Watch()
        {
            while (session.Replay.Current is not null)
            {
                Assert.True(session.Replay.Duration > TimeSpan.Zero);
                session.Scene(null, 0.5); // Every event can be drawn.
                session.Replay.Next();
            }
            Assert.Equal(
                session.Battle.Units.Select(u => (u.Unit.Id, u.Tile, u.Hp, u.HasActed)),
                session.Replay.Units.Select(u => (u.Unit.Id, u.Tile, u.Hp, u.HasActed)));
        }
    }

    /// <summary>From every reachable tile at the start of every script: all that is offered is legal, and all that is legal is offered.</summary>
    [Theory]
    [MemberData(nameof(Ids))]
    public void The_menu_offers_exactly_the_legal_actions(string id)
    {
        var script = Screen.Script(id);
        foreach (var unit in Begin().Ready)
            foreach (var tile in Begin().Battle.ReachableTiles(unit.Unit.Id))
            {
                var session = Begin();
                session.Choose(unit.Tile);
                session.Choose(tile);
                var offered = session.Choices.Select(c => c.Action).ToHashSet();
                var possible = Reference.Units.Select(u => new BattleAction(ActionKind.Attack, unit.Unit.Id, tile, u.Id))
                    .Append(new BattleAction(ActionKind.Seize, unit.Unit.Id, tile))
                    .Append(new BattleAction(ActionKind.Wait, unit.Unit.Id, tile));
                foreach (var action in possible) Assert.Equal(Begin().Battle.Submit(action) is null, offered.Contains(action));
            }

        BattleSession Begin()
        {
            var session = new BattleSession(Reference, script.Seed, script.Setup);
            session.Replay.SkipToEnd();
            return session;
        }
    }

    [Fact]
    public void Back_takes_one_step_at_a_time_and_changes_nothing()
    {
        var session = new BattleSession(Reference, 1);
        session.Replay.SkipToEnd();
        var before = Json.Write(session.Log);
        session.Choose(new Tile(1, 6));
        Assert.Equal(["lancer"], session.Targets);
        session.Choose(new Tile(3, 4));
        Assert.Equal(PlayStep.PickAction, session.Step);
        session.Choose(new Tile(4, 4)); // Pressing the enemy opens its forecast.
        Assert.Equal(PlayStep.Forecast, session.Step);
        session.Back();
        session.Back();
        Assert.Equal(PlayStep.PickTile, session.Step);
        Assert.Equal(new Tile(1, 6), session.Scene().Units[1].Tile);
        session.Back();
        Assert.Equal(PlayStep.PickUnit, session.Step);
        Assert.Equal(before, Json.Write(session.Log));
    }

    [Fact]
    public void A_path_is_the_cheapest_and_goes_round_what_is_in_the_way()
    {
        var map = new Map(Reference);
        var (start, end) = (new Tile(4, 4), new Tile(1, 5));
        var path = map.PathTo(start, end);
        Assert.Equal((start, end), (path[0], path[^1]));
        Assert.All(path.Zip(path.Skip(1)), step => Assert.Equal(1, step.First.DistanceTo(step.Second)));
        Assert.Equal(map.CostsFrom(start)[end], path.Skip(1).Sum(tile => map.At(tile)!.Cost));
        Assert.DoesNotContain(path[1], map.PathTo(start, end, tile => tile == path[1]));
        Assert.Equal([start], map.PathTo(start, start));
        Assert.Equal([start, new Tile(5, 2)], map.PathTo(start, new Tile(5, 2))); // A wall has no route.
    }
}
