using System.Text.Json;

namespace Prometheus.Simulation.Tests;

public class CombatTests
{
    private static readonly string[] Plain = ["....", "....", "...."];

    /// <summary>The worked checks use plain terrain, so fight on a small plain map.</summary>
    private static List<StrikeForecast> Fight(Pack pack, string attacker, string defender, int distance = 1, string? row = null)
    {
        pack = pack.WithGrid(row is null ? Plain : [row]);
        return Combat.Forecast(
            pack, new Map(pack),
            new Combatant(pack.Units.Single(u => u.Id == attacker), new Tile(0, 0)),
            new Combatant(pack.Units.Single(u => u.Id == defender), new Tile(distance, 0)));
    }

    [Fact]
    public void Captain_attacks_lancer() => Assert.Equal(
        [new("captain", "lancer", 86, 2, 7), new("lancer", "captain", 72, 0, 6)],
        Fight(Shared.Reference, "captain", "lancer"));

    [Fact]
    public void Captain_attacks_keep_guard_and_follows_up_at_a_lead_of_exactly_five()
    {
        var strikes = Fight(Shared.Reference, "captain", "keep_guard");
        Assert.Equal(
            [
                new("captain", "keep_guard", 93, 3, 4),
                new("keep_guard", "captain", 69, 0, 7),
                new("captain", "keep_guard", 93, 3, 4),
            ],
            strikes);
        Assert.Equal(2, Fight(Shared.Reference.With("captain", u => u with { Spd = 6 }), "captain", "keep_guard").Count);
    }

    [Fact]
    public void Forest_protects_only_the_unit_being_struck()
    {
        var strikes = Fight(Shared.Reference, "captain", "keep_guard", row: ".F");
        Assert.Equal(new("captain", "keep_guard", 78, 3, 3), strikes[0]);
        Assert.Equal(new("keep_guard", "captain", 69, 0, 7), strikes[1]);
    }

    [Fact]
    public void Forest_protects_an_attacker_from_the_counter() => Assert.Equal(
        new("lancer", "captain", 57, 0, 5),
        Fight(Shared.Reference, "captain", "lancer", row: "F.")[1]);

    [Fact]
    public void Mage_attacks_keep_guard_at_range_two_without_a_counter() => Assert.Equal(
        [new("mage", "keep_guard", 97, 3, 9)],
        Fight(Shared.Reference, "mage", "keep_guard", distance: 2));

    [Fact]
    public void Forest_protects_against_magic() => Assert.Equal(
        new("mage", "keep_guard", 82, 3, 8),
        Fight(Shared.Reference, "mage", "keep_guard", distance: 2, row: "..F")[0]);

    [Fact]
    public void Lancer_attacks_blade_with_the_relationship_both_ways() => Assert.Equal(
        [new("lancer", "blade", 82, 0, 9), new("blade", "lancer", 86, 7, 4)],
        Fight(Shared.Reference, "lancer", "blade"));

    [Fact]
    public void The_weapon_relationship_comes_from_the_pack()
    {
        var strikes = Fight(Shared.Reference with { Interactions = [] }, "lancer", "blade");
        Assert.Equal((72, 7), (strikes[0].HitChance, strikes[0].Damage));
        Assert.Equal((96, 6), (strikes[1].HitChance, strikes[1].Damage));
    }

    [Fact]
    public void A_fast_defender_earns_the_follow_up() => Assert.Equal(
        ["keep_guard", "captain", "captain"],
        Fight(Shared.Reference, "keep_guard", "captain").Select(s => s.Attacker));

    [Fact]
    public void A_fast_defender_out_of_reach_earns_nothing() => Assert.Equal(
        ["archer"],
        Fight(Shared.Reference.With("captain", u => u with { Spd = 30 }), "archer", "captain", distance: 2)
            .Select(s => s.Attacker));

    [Fact]
    public void A_bow_cannot_counter_next_to_the_attacker() =>
        Assert.Equal(["blade"], Fight(Shared.Reference.With("archer", u => u with { Spd = 8 }), "blade", "archer")
            .Select(s => s.Attacker));

    [Fact]
    public void Chances_and_damage_stay_in_bounds()
    {
        var sure = Fight(Shared.Reference.With("captain", u => u with { Skl = 300 }), "captain", "lancer")[0];
        Assert.Equal((100, 100), (sure.HitChance, sure.CritChance));
        var hopeless = Fight(
            Shared.Reference.With("lancer", u => u with { Spd = 300, Luk = 300, Def = 300 }), "captain", "lancer")[0];
        Assert.Equal((0, 0, 0), (hopeless.HitChance, hopeless.CritChance, hopeless.Damage));
    }

    [Theory]
    [InlineData(7, 3, 6, 7)] // STR covers the weight.
    [InlineData(7, 3, 1, 5)] // Two points too heavy.
    public void Battle_speed_drops_by_the_weight_beyond_strength(int speed, int weight, int strength, int expected)
    {
        var lance = Shared.Reference.Weapons["lance"] with { Weight = weight };
        var pack = Shared.Reference with { Weapons = new Dictionary<string, Weapon> { ["lance"] = lance } };
        Assert.Equal(expected, Combat.BattleSpeed(pack, Shared.Unit("captain") with { Spd = speed, Str = strength }));
    }

    [Theory]
    [InlineData(71, 72, true)]
    [InlineData(71, 73, false)]
    public void Rolls_average_down_and_must_be_below_the_chance(int first, int second, bool hits) =>
        Assert.Equal(hits, Combat.Hits(first, second, 72));

    [Fact]
    public void Dice_match_the_shared_vectors()
    {
        using var file = JsonDocument.Parse(File.ReadAllText(Path.Combine(Shared.Folder, "dice-vectors.json")));
        var vectors = file.RootElement;
        var record = vectors.GetProperty("record").GetString()!;
        var dice = new Dice(vectors.GetProperty("seed").GetInt64());
        Assert.Equal(vectors.GetProperty("history_start").GetString(), dice.History);

        var expected = vectors.GetProperty("draws").EnumerateArray().Select(v => v.GetInt32()).ToArray();
        for (var repeat = 0; repeat < 2; repeat++)
        {
            var draw = dice.DrawsFor(record);
            Assert.Equal(expected, expected.Select(_ => draw()));
        }

        dice.Commit(record);
        Assert.Equal(vectors.GetProperty("history_after").GetString(), dice.History);
    }
}
