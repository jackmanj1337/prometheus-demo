namespace Prometheus.Simulation;

/// <summary>One side of an exchange: the unit and the tile it fights from.</summary>
public sealed record Combatant(Unit Unit, Tile Tile);

/// <summary>The odds of one strike. <see cref="Damage"/> is before any critical.</summary>
public sealed record StrikeForecast(string Attacker, string Defender, int HitChance, int CritChance, int Damage);

/// <summary>Combat arithmetic. Battles and forecasts share it, so a forecast cannot disagree with play.</summary>
public static class Combat
{
    public const int FollowUpLead = 5;
    public const int CriticalMultiplier = 3;

    /// <summary>Every strike the exchange will contain, in order, if nobody falls.</summary>
    public static List<StrikeForecast> Forecast(Pack pack, Map map, Combatant attacker, Combatant defender)
    {
        var distance = attacker.Tile.DistanceTo(defender.Tile);
        var attack = Strike(pack, map, attacker, defender);
        var counter = Strike(pack, map, defender, attacker);
        var canCounter = pack.Weapons[defender.Unit.Weapon].Reaches(distance);

        List<StrikeForecast> strikes = [attack];
        if (canCounter) strikes.Add(counter);

        var lead = BattleSpeed(pack, attacker.Unit) - BattleSpeed(pack, defender.Unit);
        if (lead >= FollowUpLead) strikes.Add(attack);
        else if (-lead >= FollowUpLead && canCounter) strikes.Add(counter);
        return strikes;
    }

    /// <summary>Two rolls averaged and rounded down, against the hit chance.</summary>
    public static bool Hits(int first, int second, int chance) => (first + second) / 2 < chance;

    public static int BattleSpeed(Pack pack, Unit unit) =>
        unit.Spd - Math.Max(0, pack.Weapons[unit.Weapon].Weight - unit.Str);

    private static StrikeForecast Strike(Pack pack, Map map, Combatant striker, Combatant struck)
    {
        var (unit, target) = (striker.Unit, struck.Unit);
        var weapon = pack.Weapons[unit.Weapon];
        var ground = map.At(struck.Tile);
        var (hitBonus, damageBonus) = (0, 0);
        foreach (var rule in pack.Interactions)
            if (rule.Weapon == unit.Weapon && rule.Against == target.Weapon)
            {
                hitBonus += rule.Hit;
                damageBonus += rule.Damage;
            }

        var accuracy = 2 * unit.Skl + unit.Luk + weapon.Hit + hitBonus;
        var dodge = 2 * BattleSpeed(pack, target) + target.Luk + (ground?.Dodge ?? 0);
        var halfSkill = (int)Math.Floor(unit.Skl / 2.0); // Integer division would round a negative up.
        var power = (weapon.Attack == AttackStat.Str ? unit.Str : unit.Mag) + weapon.Might + damageBonus;
        var protection = (weapon.Defense == DefenseStat.Def ? target.Def : target.Res) + (ground?.Defense ?? 0);
        return new StrikeForecast(
            unit.Id, target.Id,
            Math.Clamp(accuracy - dodge, 0, 100),
            Math.Clamp(halfSkill + weapon.Crit - target.Luk, 0, 100),
            Math.Max(0, power - protection));
    }
}
