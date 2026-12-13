using Prometheus.Simulation;

namespace Prometheus.Presentation;

/// <summary>Describes factions and objectives from the side of the person playing.</summary>
public sealed class Person(Pack pack)
{
    /// <summary>The alliance of the first faction that a person controls.</summary>
    public string Alliance { get; } = pack.Factions.First(f => f.Controller == Controller.Person).Alliance;

    public string Turn(string faction) => Side(faction) == "Yours" ? "your turn" : $"{Side(faction).ToLowerInvariant()} turn";

    public string Side(string faction)
    {
        var found = pack.Factions.Single(f => f.Id == faction);
        return found.Alliance != Alliance ? "Enemy" : found.Controller == Controller.Person ? "Yours" : "Ally";
    }

    /// <summary>How to win and lose, from the pack's own rules.</summary>
    public string Goals
    {
        get
        {
            if (!pack.Objectives.TryGetValue(Alliance, out var rules)) return "";
            string Name(string id) => pack.Units.FirstOrDefault(u => u.Id == id)?.Name ?? id;
            var who = string.Join(" or ", pack.Units
                .Where(u => u.CanSeize && pack.Factions.Single(f => f.Id == u.Faction).Alliance == Alliance).Select(u => u.Name));
            var places = rules.Victory.OfType<SeizeRule>().Count();
            var win = places == 0 ? "" : $"Win: {who} uses Seize on {(places == 1 ? "the gold-edged tile" : "every gold-edged tile")}.";
            var lose = rules.Defeat.Select(rule => rule switch
            {
                ProtectRule protect => $"{Name(protect.Unit)} falls",
                TurnLimitRule limit => $"turn {limit.Turns} ends",
                _ => rule.ToString(),
            }).ToList();
            return lose.Count == 0 ? win : $"{win} Lose: {string.Join(", or ", lose)}.".TrimStart();
        }
    }
}
