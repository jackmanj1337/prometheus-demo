using static Prometheus.Simulation.Tests.Shared;

namespace Prometheus.Simulation.Tests;

public class BattleTests
{
    private static BattleSetup Moving(params (string Id, UnitSetup Change)[] changes) =>
        new(Units: changes.ToDictionary(c => c.Id, c => c.Change));

    private static ActionCommitted LastAction(Battle battle, string unit) =>
        battle.Events.OfType<ActionCommitted>().Last(a => a.Unit == unit);

    // Movement

    [Fact]
    public void Captains_shortest_route_to_the_objective_costs_eleven() =>
        Assert.Equal(11, new Map(Reference).CostsFrom(new Tile(0, 6))[new Tile(6, 1)]);

    [Fact]
    public void Units_pass_allies_but_not_enemies_and_stop_on_neither()
    {
        var battle = new Battle(
            Reference.WithGrid("......").Placing(("captain", 1, 0), ("blade", 2, 0), ("lancer", 4, 0)), 1);
        Assert.Equal([new(0, 0), new(1, 0), new(3, 0)], battle.ReachableTiles("captain"));
    }

    [Fact]
    public void Forest_costs_two_and_walls_block()
    {
        var pack = Reference.WithGrid("..F.#.").Placing(("captain", 0, 0)).With("captain", u => u with { Mov = 3 });
        Assert.Equal([new(0, 0), new(1, 0), new(2, 0)], new Battle(pack, 1).ReachableTiles("captain"));
        pack = pack.With("captain", u => u with { Mov = 9 });
        Assert.Equal(new Tile(3, 0), new Battle(pack, 1).ReachableTiles("captain")[^1]);
    }

    // Actions

    [Fact]
    public void Rejections_follow_the_stated_order_and_change_nothing()
    {
        var battle = new Battle(Reference, 1);
        var before = battle.Events.Count;
        Assert.Equal(RejectReason.NotYourUnit, battle.Submit(Attack("lancer", 9, 9, "nobody")));
        Assert.Equal(RejectReason.NotYourUnit, battle.Submit(Wait("nobody", 0, 0)));
        Assert.Equal(RejectReason.CannotReach, battle.Submit(Attack("captain", 7, 7, "nobody")));
        Assert.Equal(RejectReason.CannotReach, battle.Submit(Wait("captain", 0, 7)));
        Assert.Equal(RejectReason.InvalidTarget, battle.Submit(Attack("captain", 0, 6, "blade")));
        Assert.Equal(RejectReason.InvalidTarget, battle.Submit(Attack("captain", 0, 6, "lancer")));
        Assert.Equal(RejectReason.CannotSeize, battle.Submit(Seize("captain", 0, 6)));
        Assert.Equal(before, battle.Events.Count);
        Assert.Equal(new Tile(0, 6), battle.Units[0].Tile);

        Assert.Null(battle.Submit(Wait("captain", 0, 5)));
        Assert.Equal(RejectReason.AlreadyActed, battle.Submit(Wait("captain", 7, 7)));
    }

    [Fact]
    public void Nothing_is_accepted_once_the_battle_is_over()
    {
        var battle = new Battle(Reference, 1, new BattleSetup(Turn: 8));
        Assert.Null(battle.Submit(EndPhase));
        Assert.Equal(RejectReason.BattleOver, battle.Submit(EndPhase));
        Assert.Equal(RejectReason.BattleOver, battle.Submit(Wait("captain", 0, 6)));
        Assert.IsType<BattleEnded>(battle.Events[^1]);
    }

    [Fact]
    public void Units_are_ready_again_next_turn()
    {
        var battle = new Battle(Reference.Placing(("captain", 0, 6)), 1);
        battle.Submit(Wait("captain", 0, 5));
        battle.Submit(EndPhase);
        Assert.Equal(2, battle.Turn);
        Assert.Null(battle.Submit(Wait("captain", 0, 4)));
    }

    [Fact]
    public void Looking_changes_nothing_and_the_forecast_matches_the_strike()
    {
        var setup = Moving(("captain", new(Tile: new Tile(3, 4))));
        var plain = new Battle(Reference, 3, setup);
        var curious = new Battle(Reference, 3, setup);
        var forecast = curious.Forecast("captain", new Tile(3, 4), "lancer");
        curious.ReachableTiles("captain");
        curious.TargetsFrom("captain", new Tile(3, 4));
        curious.CanSeizeAt("captain", new Tile(6, 1));
        plain.Submit(Attack("captain", 3, 4, "lancer"));
        curious.Submit(Attack("captain", 3, 4, "lancer"));

        var strikes = curious.Events.OfType<StrikeMade>().ToList();
        Assert.Equal(strikes.Select(s => (s.Attacker, s.HitChance, s.CritChance)),
            forecast.Take(strikes.Count).Select(f => (f.Attacker, f.HitChance, f.CritChance)));
        Assert.Equal(Written(plain), Written(curious));
    }

    [Fact]
    public void A_critical_triples_damage_and_the_log_keeps_the_excess()
    {
        // Every hit is a critical: 9 becomes 27, more than the 22 health left.
        var pack = Reference.Placing(("mage", 6, 3), ("keep_guard", 6, 1)).With("mage", u => u with { Skl = 200 }).WithoutObjectives();
        var battle = new Battle(pack, 1);
        battle.Submit(Attack("mage", 6, 3, "keep_guard"));
        var strike = Assert.Single(battle.Events.OfType<StrikeMade>());
        Assert.Equal((true, 27, 0), (strike.Crit, strike.Damage, strike.HpLeft));
        Assert.Equal(new UnitDefeated("keep_guard"), battle.Events[^1]);
    }

    [Fact]
    public void A_critical_roll_must_be_below_the_chance()
    {
        // Pack numbers do not affect the dice, so find the roll first and then set the chance around it.
        StrikeMade FirstStrike(int weaponCrit)
        {
            var weapons = Reference.Weapons.ToDictionary();
            weapons["tome"] = weapons["tome"] with { Crit = weaponCrit };
            var battle = new Battle(Reference with { Weapons = weapons }, 9,
                new BattleSetup(Remove: ["archer"], Units: Moving(("mage", new(Tile: new Tile(6, 3)))).Units));
            battle.Submit(Attack("mage", 6, 3, "keep_guard"));
            return battle.Events.OfType<StrikeMade>().First();
        }

        var halfSkill = Unit("mage").Skl / 2;
        var roll = FirstStrike(0).CritRoll!.Value;
        Assert.Equal((roll, false), (FirstStrike(roll - halfSkill).CritChance, FirstStrike(roll - halfSkill).Crit));
        Assert.True(FirstStrike(roll + 1 - halfSkill).Crit);
    }

    [Fact]
    public void A_miss_draws_no_critical_roll()
    {
        var pack = Reference.Placing(("captain", 3, 4), ("lancer", 4, 4)).With("lancer", u => u with { Luk = 500 });
        var battle = new Battle(pack, 1);
        battle.Submit(Attack("captain", 3, 4, "lancer"));
        var miss = battle.Events.OfType<StrikeMade>().First();
        Assert.Equal((false, null, false, 0, 18), (miss.Hit, miss.CritRoll, miss.Crit, miss.Damage, miss.HpLeft));
    }

    [Fact]
    public void The_exchange_stops_when_a_unit_falls()
    {
        var battle = new Battle(
            Reference.Placing(("captain", 3, 4), ("lancer", 4, 4)).With("captain", u => u with { Skl = 200 }), 1,
            Moving(("lancer", new(Hp: 1))));
        battle.Submit(Attack("captain", 3, 4, "lancer"));
        Assert.Single(battle.Events.OfType<StrikeMade>());
        Assert.Null(battle.Result); // No automatic rout.
    }

    // Objectives

    [Fact]
    public void Every_victory_rule_must_be_met()
    {
        var pack = Reference.Placing(("captain", 0, 0))
            .WithObjectives([new SeizeRule(new Tile(0, 0)), new SeizeRule(new Tile(1, 0))]);
        var battle = new Battle(pack, 1);
        battle.Submit(Seize("captain", 0, 0));
        Assert.Null(battle.Result);
        battle.Submit(EndPhase);
        battle.Submit(Seize("captain", 1, 0));
        Assert.Equal(new BattleResult("allies", Outcome.Victory, EndReason.Seize), battle.Result);
    }

    [Fact]
    public void Defeat_is_checked_before_victory()
    {
        // The protected unit is already missing when the objective is seized.
        var pack = Reference.Placing(("captain", 0, 0))
            .WithObjectives([new SeizeRule(new Tile(0, 0))], new ProtectRule("blade"));
        var battle = new Battle(pack, 1);
        battle.Submit(Seize("captain", 0, 0));
        Assert.Equal(new BattleResult("allies", Outcome.Defeat, EndReason.Protect), battle.Result);
    }

    [Fact]
    public void The_turn_limit_allows_the_whole_last_turn()
    {
        var battle = new Battle(Reference.Placing(("captain", 0, 6)), 1, new BattleSetup(Turn: 7));
        battle.Submit(EndPhase);
        Assert.Null(battle.Result);
        battle.Submit(EndPhase);
        Assert.Equal(
            [new PhaseEnded(8, "enemy"), new BattleEnded(9, "allies", Outcome.Defeat, EndReason.TurnLimit)],
            battle.Events.TakeLast(2));
    }

    // Enemy choices

    private static ActionCommitted EnemyMove(Pack pack, string unit = "lancer")
    {
        var battle = new Battle(pack.WithoutObjectives(), 1);
        battle.Submit(EndPhase);
        return LastAction(battle, unit);
    }

    [Fact]
    public void The_target_is_nearest_by_movement_not_by_distance()
    {
        // Captain is two tiles away but behind a wall. Blade costs less to get to.
        var move = EnemyMove(Reference.WithGrid("..#....", "..#....", ".......")
            .Placing(("captain", 1, 0), ("lancer", 3, 0), ("blade", 6, 1)).With("lancer", u => u with { Mov = 1 }));
        Assert.Equal((new Tile(4, 0), ActionKind.Wait), (move.To, move.Do));
    }

    [Fact]
    public void A_hostile_cut_off_by_walls_is_ignored_unless_all_are()
    {
        string[] split = [".#.......", ".#......."];
        var open = EnemyMove(Reference.WithGrid(split).Placing(("captain", 0, 0), ("lancer", 3, 0), ("blade", 8, 0)));
        Assert.Equal((new Tile(7, 0), "blade"), (open.To, open.Target));
        var shut = EnemyMove(Reference.WithGrid(split).Placing(("captain", 0, 0), ("lancer", 5, 0)));
        Assert.Equal((new Tile(2, 0), ActionKind.Wait), (shut.To, shut.Do));
    }

    [Fact]
    public void Target_ties_go_to_the_first_listed()
    {
        var pack = Reference.WithGrid("...............").With("lancer", u => u with { Mov = 1 });
        Assert.Equal(new Tile(6, 0), EnemyMove(pack.Placing(("captain", 0, 0), ("blade", 14, 0), ("lancer", 7, 0))).To);
        Assert.Equal(new Tile(8, 0), EnemyMove(pack.Placing(("blade", 14, 0), ("captain", 0, 0), ("lancer", 7, 0))).To);
    }

    [Fact]
    public void Destination_ties_go_to_the_lowest_row_then_column()
    {
        var move = EnemyMove(Reference.WithGrid(".....", ".....", ".....", ".....", ".....")
            .Placing(("captain", 2, 2), ("lancer", 4, 4)).With("lancer", u => u with { Mov = 9 }));
        Assert.Equal(new Tile(2, 1), move.To);
    }

    [Fact]
    public void The_attack_goes_to_the_nearest_in_range_even_if_not_the_target()
    {
        // Steep ground makes Blade the target, but Captain is the one in reach.
        var steep = new Dictionary<string, Terrain>(Reference.Terrain);
        steep["F"] = steep["F"] with { Cost = 9 };
        var move = EnemyMove((Reference with { Terrain = steep }).WithGrid(".F....")
            .Placing(("captain", 1, 0), ("lancer", 2, 0), ("blade", 4, 0)).With("lancer", u => u with { Mov = 0 }));
        Assert.Equal((ActionKind.Attack, "captain"), (move.Do, move.Target));
    }

    [Fact]
    public void A_hostile_inside_the_minimum_range_is_not_attacked()
    {
        var move = EnemyMove(Reference.WithGrid("........")
            .Placing(("mage", 2, 0), ("archer", 1, 0), ("blade", 3, 0)).With("archer", u => u with { Mov = 0 }), "archer");
        Assert.Equal((ActionKind.Attack, "blade"), (move.Do, move.Target));
    }

    [Fact]
    public void With_nobody_to_fight_an_enemy_waits_in_place()
    {
        var move = EnemyMove(Reference.Placing(("lancer", 4, 4)));
        Assert.Equal(new ActionCommitted("lancer", new Tile(4, 4), new Tile(4, 4), ActionKind.Wait, null), move);
    }

    [Fact]
    public void Each_enemy_acts_once_in_pack_order()
    {
        var battle = new Battle(Reference, 1);
        battle.Submit(EndPhase);
        Assert.Equal(["lancer", "archer", "keep_guard"], battle.Events.OfType<ActionCommitted>().Select(a => a.Unit));
    }

    [Fact]
    public void A_battle_without_a_person_is_refused() => Assert.Throws<InvalidDataException>(() => new Battle(
        Reference with { Factions = Reference.Factions.Select(f => f with { Controller = Controller.Ai }).ToList() }, 1));

    private static string Written(Battle battle) => Json.Write(new BattleLog([], battle.Result, battle.Events));
}
